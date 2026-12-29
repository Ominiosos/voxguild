defmodule VoxGuild.Messaging do
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Communities
  alias VoxGuild.Communities.{Channel, ServerMember}
  alias VoxGuild.DiceEngine
  alias VoxGuild.Messaging.{DmMessage, DmThread, Message}
  alias VoxGuild.Repo

  # ==============================
  # Server Channel Messages
  # ==============================

  defp parallel_db_enabled? do
    VoxGuild.Repo.__adapter__() != Ecto.Adapters.SQLite3
  end

  def list_messages(%User{} = user, channel_id, limit \\ 100) do
    {channel, rows} =
      if parallel_db_enabled?() do
        t_ch = Task.async(fn -> Communities.get_channel(channel_id) end)

        t_rows =
          Task.async(fn ->
            Message
            |> where([m], m.channel_id == ^channel_id and is_nil(m.parent_message_id))
            |> order_by([m], desc: m.inserted_at)
            |> limit(^limit)
            |> preload(:author)
            |> Repo.all()
            |> Enum.reverse()
          end)

        {Task.await(t_ch, 15_000), Task.await(t_rows, 15_000)}
      else
        ch = Communities.get_channel(channel_id)

        r =
          if ch do
            Message
            |> where([m], m.channel_id == ^channel_id and is_nil(m.parent_message_id))
            |> order_by([m], desc: m.inserted_at)
            |> limit(^limit)
            |> preload(:author)
            |> Repo.all()
            |> Enum.reverse()
          else
            []
          end

        {ch, r}
      end

    case channel do
      nil ->
        {:error, :not_found}

      %Channel{} = channel ->
        row_ids = Enum.map(rows, & &1.id)

        {is_member, roles_by_user, reply_counts} =
          if parallel_db_enabled?() do
            t_mem = Task.async(fn -> Communities.member?(channel.server_id, user.id) end)
            t_roles = Task.async(fn -> load_role_meta(channel.server_id) end)
            t_replies = Task.async(fn -> load_thread_reply_counts(row_ids) end)
            {Task.await(t_mem, 15_000), Task.await(t_roles, 15_000), Task.await(t_replies, 15_000)}
          else
            mem_ok = Communities.member?(channel.server_id, user.id)
            r_meta = if mem_ok, do: load_role_meta(channel.server_id), else: %{}
            r_cnt = if mem_ok, do: load_thread_reply_counts(row_ids), else: %{}
            {mem_ok, r_meta, r_cnt}
          end

        if is_member do
          messages =
            Enum.map(rows, fn m ->
              Message.to_json(
                m,
                Map.get(roles_by_user, m.author_id, %{}),
                %{thread_reply_count: Map.get(reply_counts, m.id, 0)}
              )
            end)

          {:ok, messages}
        else
          {:error, :forbidden}
        end
    end
  end

  def list_thread_messages(%User{} = user, channel_id, parent_message_id) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id),
         %Message{channel_id: ^channel_id} = parent <-
           Message |> Repo.get(parent_message_id) |> maybe_preload_author() do
      roles_by_user = load_role_meta(channel.server_id)

      replies =
        Message
        |> where([m], m.channel_id == ^channel_id and m.parent_message_id == ^parent_message_id)
        |> order_by([m], asc: m.inserted_at)
        |> preload(:author)
        |> Repo.all()

      parent_json =
        Message.to_json(
          parent,
          Map.get(roles_by_user, parent.author_id, %{}),
          %{thread_reply_count: length(replies)}
        )

      replies_json =
        Enum.map(replies, fn r ->
          Message.to_json(r, Map.get(roles_by_user, r.author_id, %{}))
        end)

      {:ok, %{parent: parent_json, messages: replies_json}}
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :not_found}
    end
  end

  def list_pinned_messages(%User{} = user, channel_id) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id) do
      roles_by_user = load_role_meta(channel.server_id)

      pins =
        Message
        |> where([m], m.channel_id == ^channel_id and m.pinned == true)
        |> order_by([m], desc: m.pinned_at, desc: m.inserted_at)
        |> limit(50)
        |> preload(:author)
        |> Repo.all()
        |> Enum.map(fn m ->
          Message.to_json(m, Map.get(roles_by_user, m.author_id, %{}))
        end)

      {:ok, pins}
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def search_server_messages(%User{} = user, server_id, raw_query) do
    q = to_string(raw_query || "") |> String.trim()

    with true <- Communities.member?(server_id, user.id) do
      if String.length(q) < 2 do
        {:ok, []}
      else
        pattern = "%#{String.downcase(q)}%"
        roles_by_user = load_role_meta(server_id)

        channels_map =
          Communities.list_channels(server_id)
          |> Map.new(&{&1.id, &1.name})

        channel_ids = Map.keys(channels_map)

        rows =
          if channel_ids == [] do
            []
          else
            Message
            |> where(
              [m],
              m.channel_id in ^channel_ids and
                like(fragment("LOWER(?)", m.content), ^pattern)
            )
            |> order_by([m], desc: m.inserted_at)
            |> limit(40)
            |> preload(:author)
            |> Repo.all()
          end

        results =
          Enum.map(rows, fn m ->
            Message.to_json(
              m,
              Map.get(roles_by_user, m.author_id, %{}),
              %{channel_name: Map.get(channels_map, m.channel_id)}
            )
          end)

        {:ok, results}
      end
    else
      false -> {:error, :forbidden}
    end
  end

  def create_message(%User{} = user, channel_id, attrs) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id),
         {:ok, evaluated_content, roll_data} <-
           DiceEngine.maybe_evaluate(
             attrs["content"],
             attrs["rollFormula"] || attrs["roll_formula"]
           ) do
      reply_id = attrs["reply_to_message_id"] || attrs["replyToMessageId"]
      reply_meta = fetch_reply_meta(Message, reply_id)
      parent_id = normalize_uuid(attrs["parent_message_id"] || attrs["parentMessageId"])
      thread_title = normalize_optional_str(attrs["thread_title"] || attrs["threadTitle"])
      poll_data = build_initial_poll(attrs["poll"] || attrs["pollData"] || attrs["poll_data"])

      changeset =
        %Message{}
        |> Message.changeset(%{
          channel_id: channel_id,
          author_id: user.id,
          content: evaluated_content || "",
          image_url: attrs["image_url"] || attrs["imageUrl"],
          attachment_url: attrs["attachment_url"] || attrs["attachmentUrl"],
          attachment_name: attrs["attachment_name"] || attrs["attachmentName"],
          reply_to_message_id: reply_meta.id,
          reply_to_author_name: reply_meta.author_name,
          reply_to_preview: reply_meta.preview,
          parent_message_id: parent_id,
          thread_title: if(is_nil(parent_id), do: thread_title, else: nil),
          poll_data: poll_data,
          roll_data: roll_data
        })

      with {:ok, msg} <- Repo.insert(changeset) do
        msg = %{msg | author: user}
        role_meta = load_single_role_meta(channel.server_id, user.id)
        payload = Message.to_json(msg, role_meta)

        if is_binary(parent_id) do
          maybe_update_parent_thread_meta(channel, parent_id, thread_title)
          safe_broadcast("channel:#{channel_id}", "thread_message_created", payload)
        else
          safe_broadcast("channel:#{channel_id}", "message_created", payload)
        end

        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      {:error, reason} when is_binary(reason) -> {:error, {:bad_roll, reason}}
    end
  end

  def update_message(%User{} = user, channel_id, message_id, new_content) do
    trimmed = to_string(new_content || "") |> String.trim()

    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id),
         %Message{channel_id: ^channel_id} = msg <- Repo.get(Message, message_id),
         true <- msg.author_id == user.id do
      if trimmed == "" and is_nil(msg.image_url) and is_nil(msg.attachment_url) do
        {:error, :empty_message}
      else
        with {:ok, updated} <-
               msg
               |> Message.changeset(%{content: trimmed, edited: true})
               |> Repo.update() do
          updated = Repo.preload(updated, :author)
          role_meta = load_single_role_meta(channel.server_id, updated.author_id)
          reply_count = count_thread_replies(updated.id)
          payload = Message.to_json(updated, role_meta, %{thread_reply_count: reply_count})
          safe_broadcast("channel:#{channel_id}", "message_updated", payload)
          {:ok, payload}
        end
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :not_found}
    end
  end

  def toggle_pin(%User{} = user, channel_id, message_id) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         server <- Communities.get_server(channel.server_id),
         %Message{channel_id: ^channel_id} = msg <- Repo.get(Message, message_id),
         true <-
           msg.author_id == user.id or
             Communities.has_permission?(server, user.id, :can_moderate_messages) or
             Communities.has_permission?(server, user.id, :can_manage_channels) do
      next_pin = not (msg.pinned || false)
      next_at = if next_pin, do: DateTime.utc_now() |> DateTime.truncate(:second), else: nil

      with {:ok, updated} <-
             msg
             |> Message.changeset(%{pinned: next_pin, pinned_at: next_at})
             |> Repo.update() do
        updated = Repo.preload(updated, :author)
        role_meta = load_single_role_meta(channel.server_id, updated.author_id)
        reply_count = count_thread_replies(updated.id)
        payload = Message.to_json(updated, role_meta, %{thread_reply_count: reply_count})
        safe_broadcast("channel:#{channel_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :not_found}
    end
  end

  def vote_poll(%User{} = user, channel_id, message_id, option_id) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id),
         %Message{channel_id: ^channel_id} = msg <- Repo.get(Message, message_id),
         true <- is_map(msg.poll_data) do
      updated_poll = flip_poll_vote(msg.poll_data, to_string(option_id), user.id)

      with {:ok, updated} <- msg |> Message.changeset(%{poll_data: updated_poll}) |> Repo.update() do
        updated = Repo.preload(updated, :author)
        role_meta = load_single_role_meta(channel.server_id, updated.author_id)
        reply_count = count_thread_replies(updated.id)
        payload = Message.to_json(updated, role_meta, %{thread_reply_count: reply_count})
        safe_broadcast("channel:#{channel_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :not_found}
    end
  end

  def toggle_reaction(%User{} = user, channel_id, message_id, emoji) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id),
         %Message{channel_id: ^channel_id} = msg <- Repo.get(Message, message_id) do
      updated_reactions = flip_reaction(msg.reactions || %{}, emoji, user.id)

      with {:ok, updated} <- msg |> Message.changeset(%{reactions: updated_reactions}) |> Repo.update() do
        updated = Repo.preload(updated, :author)
        role_meta = load_single_role_meta(channel.server_id, updated.author_id)
        reply_count = count_thread_replies(updated.id)
        payload = Message.to_json(updated, role_meta, %{thread_reply_count: reply_count})
        safe_broadcast("channel:#{channel_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :not_found}
    end
  end

  def delete_message(%User{} = user, channel_id, message_id) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         server <- Communities.get_server(channel.server_id),
         %Message{channel_id: ^channel_id} = msg <- Repo.get(Message, message_id),
         true <- msg.author_id == user.id || Communities.has_permission?(server, user.id, :can_moderate_messages),
         {:ok, _} <- Repo.delete(msg) do
      if is_binary(msg.parent_message_id) do
        broadcast_parent_thread_refresh(channel, msg.parent_message_id)
      end

      safe_broadcast("channel:#{channel_id}", "message_deleted", %{
        id: message_id,
        channelId: channel_id,
        parentMessageId: msg.parent_message_id
      })

      :ok
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  # ==============================
  # Direct Messages (DMs)
  # ==============================

  def list_dm_threads(%User{id: user_id}) do
    DmThread
    |> where([t], t.user_a_id == ^user_id or t.user_b_id == ^user_id)
    |> order_by([t], desc: t.last_message_at, desc: t.updated_at)
    |> preload([:user_a, :user_b])
    |> Repo.all()
    |> Enum.map(&DmThread.to_json(&1, user_id))
  end

  def open_or_create_dm_thread(%User{} = user, peer_id) do
    if user.id == peer_id do
      {:error, :cannot_dm_self}
    else
      with %User{} = peer <- Repo.get(User, peer_id) do
        {a_id, b_id} = order_pair(user.id, peer.id)

        thread =
          case Repo.get_by(DmThread, user_a_id: a_id, user_b_id: b_id) do
            nil ->
              if peer.allow_dms == false do
                :blocked
              else
                %DmThread{}
                |> DmThread.changeset(%{user_a_id: a_id, user_b_id: b_id})
                |> Repo.insert!()
              end

            existing ->
              existing
          end

        case thread do
          :blocked ->
            {:error, :dms_disabled}

          %DmThread{} = t ->
            preloaded = Repo.preload(t, [:user_a, :user_b])
            {:ok, DmThread.to_json(preloaded, user.id)}
        end
      else
        nil -> {:error, :not_found}
      end
    end
  end

  def get_dm_thread_for_user(thread_id, user_id) do
    case Repo.get(DmThread, thread_id) do
      %DmThread{user_a_id: a, user_b_id: b} = t when a == user_id or b == user_id ->
        {:ok, t}

      nil ->
        {:error, :not_found}

      _ ->
        {:error, :forbidden}
    end
  end

  def list_dm_messages(%User{id: user_id}, thread_id, limit \\ 100) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user_id) do
      msgs =
        DmMessage
        |> where([m], m.thread_id == ^thread_id)
        |> order_by([m], desc: m.inserted_at)
        |> limit(^limit)
        |> preload(:author)
        |> Repo.all()
        |> Enum.reverse()
        |> Enum.map(&DmMessage.to_json/1)

      {:ok, msgs}
    end
  end

  def list_dm_pinned_messages(%User{id: user_id}, thread_id) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user_id) do
      pins =
        DmMessage
        |> where([m], m.thread_id == ^thread_id and m.pinned == true)
        |> order_by([m], desc: m.pinned_at, desc: m.inserted_at)
        |> limit(50)
        |> preload(:author)
        |> Repo.all()
        |> Enum.map(&DmMessage.to_json/1)

      {:ok, pins}
    end
  end

  def create_dm_message(%User{} = user, thread_id, attrs) do
    with {:ok, thread} <- get_dm_thread_for_user(thread_id, user.id),
         {:ok, evaluated_content, roll_data} <-
           DiceEngine.maybe_evaluate(
             attrs["content"],
             attrs["rollFormula"] || attrs["roll_formula"]
           ) do
      reply_id = attrs["reply_to_message_id"] || attrs["replyToMessageId"]
      reply_meta = fetch_reply_meta(DmMessage, reply_id)
      content = evaluated_content || ""
      image_url = attrs["image_url"] || attrs["imageUrl"]
      attachment_url = attrs["attachment_url"] || attrs["attachmentUrl"]
      attachment_name = attrs["attachment_name"] || attrs["attachmentName"]
      poll_data = build_initial_poll(attrs["poll"] || attrs["pollData"] || attrs["poll_data"])

      changeset =
        %DmMessage{}
        |> DmMessage.changeset(%{
          thread_id: thread_id,
          author_id: user.id,
          content: content,
          image_url: image_url,
          attachment_url: attachment_url,
          attachment_name: attachment_name,
          reply_to_message_id: reply_meta.id,
          reply_to_author_name: reply_meta.author_name,
          reply_to_preview: reply_meta.preview,
          poll_data: poll_data,
          roll_data: roll_data
        })

      with {:ok, msg} <- Repo.insert(changeset) do
        preview =
          cond do
            is_map(roll_data) -> "🎲 #{roll_data["formula"]} → #{roll_data["total"]}"
            is_map(poll_data) -> "📊 #{poll_data["question"]}"
            String.trim(content) != "" -> String.slice(content, 0, 80)
            is_binary(attachment_name) and attachment_name != "" -> "📎 #{attachment_name}"
            true -> "📷 Imagem"
          end

        thread
        |> DmThread.changeset(%{
          last_message_preview: preview,
          last_message_at: DateTime.utc_now() |> DateTime.truncate(:second)
        })
        |> Repo.update()

        payload = msg |> Repo.preload(:author) |> DmMessage.to_json()
        safe_broadcast("dm:#{thread_id}", "message_created", payload)
        {:ok, payload}
      end
    else
      {:error, reason} when is_binary(reason) -> {:error, {:bad_roll, reason}}
      err -> err
    end
  end

  def update_dm_message(%User{} = user, thread_id, message_id, new_content) do
    trimmed = to_string(new_content || "") |> String.trim()

    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user.id),
         %DmMessage{thread_id: ^thread_id} = msg <- Repo.get(DmMessage, message_id),
         true <- msg.author_id == user.id do
      if trimmed == "" and is_nil(msg.image_url) and is_nil(msg.attachment_url) do
        {:error, :empty_message}
      else
        with {:ok, updated} <-
               msg
               |> DmMessage.changeset(%{content: trimmed, edited: true})
               |> Repo.update() do
          payload = updated |> Repo.preload(:author) |> DmMessage.to_json()
          safe_broadcast("dm:#{thread_id}", "message_updated", payload)
          {:ok, payload}
        end
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      err -> err
    end
  end

  def delete_dm_message(%User{} = user, thread_id, message_id) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user.id),
         %DmMessage{thread_id: ^thread_id} = msg <- Repo.get(DmMessage, message_id),
         true <- msg.author_id == user.id,
         {:ok, _} <- Repo.delete(msg) do
      safe_broadcast("dm:#{thread_id}", "message_deleted", %{
        id: message_id,
        threadId: thread_id
      })

      :ok
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      err -> err
    end
  end

  def toggle_dm_pin(%User{} = user, thread_id, message_id) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user.id),
         %DmMessage{thread_id: ^thread_id} = msg <- Repo.get(DmMessage, message_id) do
      next_pin = not (msg.pinned || false)
      next_at = if next_pin, do: DateTime.utc_now() |> DateTime.truncate(:second), else: nil

      with {:ok, updated} <-
             msg
             |> DmMessage.changeset(%{pinned: next_pin, pinned_at: next_at})
             |> Repo.update() do
        payload = updated |> Repo.preload(:author) |> DmMessage.to_json()
        safe_broadcast("dm:#{thread_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      err -> err
    end
  end

  def vote_dm_poll(%User{} = user, thread_id, message_id, option_id) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user.id),
         %DmMessage{thread_id: ^thread_id} = msg <- Repo.get(DmMessage, message_id),
         true <- is_map(msg.poll_data) do
      updated_poll = flip_poll_vote(msg.poll_data, to_string(option_id), user.id)

      with {:ok, updated} <- msg |> DmMessage.changeset(%{poll_data: updated_poll}) |> Repo.update() do
        payload = updated |> Repo.preload(:author) |> DmMessage.to_json()
        safe_broadcast("dm:#{thread_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :not_found}
      err -> err
    end
  end

  def toggle_dm_reaction(%User{} = user, thread_id, message_id, emoji) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user.id),
         %DmMessage{thread_id: ^thread_id} = msg <- Repo.get(DmMessage, message_id) do
      updated_reactions = flip_reaction(msg.reactions || %{}, emoji, user.id)

      with {:ok, updated} <- msg |> DmMessage.changeset(%{reactions: updated_reactions}) |> Repo.update() do
        payload = updated |> Repo.preload(:author) |> DmMessage.to_json()
        safe_broadcast("dm:#{thread_id}", "message_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      err -> err
    end
  end

  # ==============================
  # Helpers
  # ==============================

  defp build_initial_poll(raw) when is_map(raw) do
    question = to_string(raw["question"] || "") |> String.trim() |> String.slice(0, 180)
    raw_opts = raw["options"]

    opts =
      if is_list(raw_opts) do
        raw_opts
        |> Enum.map(fn
          o when is_binary(o) -> String.trim(o)
          %{"label" => l} -> String.trim(to_string(l))
          _ -> ""
        end)
        |> Enum.reject(&(&1 == ""))
        |> Enum.take(8)
      else
        []
      end

    if question != "" and length(opts) >= 2 do
      %{
        "question" => question,
        "multiSelect" => raw["multiSelect"] == true or raw["multi_select"] == true,
        "options" =>
          opts
          |> Enum.with_index()
          |> Enum.map(fn {label, idx} ->
            %{"id" => Integer.to_string(idx), "label" => String.slice(label, 0, 100), "votes" => []}
          end)
      }
    else
      nil
    end
  end

  defp build_initial_poll(_), do: nil

  defp flip_poll_vote(poll_data, option_id, user_id) do
    multi = poll_data["multiSelect"] == true
    options = poll_data["options"] || []

    updated_options =
      Enum.map(options, fn opt ->
        id = to_string(opt["id"])
        votes = opt["votes"] || []

        cond do
          id == option_id ->
            next_votes =
              if user_id in votes, do: List.delete(votes, user_id), else: votes ++ [user_id]

            Map.put(opt, "votes", next_votes)

          not multi ->
            Map.put(opt, "votes", List.delete(votes, user_id))

          true ->
            opt
        end
      end)

    Map.put(poll_data, "options", updated_options)
  end

  defp load_thread_reply_counts([]), do: %{}

  defp load_thread_reply_counts(parent_ids) do
    Message
    |> where([m], m.parent_message_id in ^parent_ids)
    |> group_by([m], m.parent_message_id)
    |> select([m], {m.parent_message_id, count(m.id)})
    |> Repo.all()
    |> Map.new()
  end

  defp count_thread_replies(parent_id) do
    Repo.aggregate(
      from(m in Message, where: m.parent_message_id == ^parent_id),
      :count,
      :id
    )
  end

  defp maybe_update_parent_thread_meta(%Channel{} = channel, parent_id, proposed_title) do
    case Repo.get(Message, parent_id) do
      %Message{} = parent ->
        parent =
          if is_nil(parent.thread_title) and is_binary(proposed_title) and proposed_title != "" do
            case parent |> Message.changeset(%{thread_title: proposed_title}) |> Repo.update() do
              {:ok, p} -> p
              _ -> parent
            end
          else
            parent
          end

        broadcast_parent_thread_refresh(channel, parent.id)

      _ ->
        :ok
    end
  end

  defp broadcast_parent_thread_refresh(%Channel{} = channel, parent_id) do
    case Message |> Repo.get(parent_id) |> maybe_preload_author() do
      %Message{} = parent ->
        role_meta = load_single_role_meta(channel.server_id, parent.author_id)
        cnt = count_thread_replies(parent.id)
        payload = Message.to_json(parent, role_meta, %{thread_reply_count: cnt})
        safe_broadcast("channel:#{channel.id}", "message_updated", payload)

      _ ->
        :ok
    end
  end

  defp normalize_uuid(v) when is_binary(v) do
    trimmed = String.trim(v)
    if Ecto.UUID.cast(trimmed) != :error, do: trimmed, else: nil
  end

  defp normalize_uuid(_), do: nil

  defp normalize_optional_str(v) when is_binary(v) do
    trimmed = String.trim(v)
    if trimmed == "", do: nil, else: String.slice(trimmed, 0, 80)
  end

  defp normalize_optional_str(_), do: nil

  defp flip_reaction(reactions, emoji, user_id) do
    cleaned = VoxGuild.Media.canonicalize_reaction_key(to_string(emoji))
    if cleaned == "", do: reactions, else: do_flip(reactions, cleaned, user_id)
  end

  defp do_flip(reactions, emoji, user_id) do
    current = Map.get(reactions, emoji, [])

    next =
      if user_id in current do
        List.delete(current, user_id)
      else
        current ++ [user_id]
      end

    if next == [] do
      Map.delete(reactions, emoji)
    else
      Map.put(reactions, emoji, next)
    end
  end

  defp fetch_reply_meta(_schema, nil), do: %{id: nil, author_name: nil, preview: nil}
  defp fetch_reply_meta(_schema, ""), do: %{id: nil, author_name: nil, preview: nil}

  defp fetch_reply_meta(schema, reply_id) do
    case schema |> Repo.get(reply_id) |> maybe_preload_author() do
      nil ->
        %{id: nil, author_name: nil, preview: nil}

      msg ->
        preview =
          cond do
            is_map(Map.get(msg, :roll_data)) ->
              "🎲 #{msg.roll_data["formula"]} → #{msg.roll_data["total"]}"

            String.trim(msg.content || "") != "" ->
              String.slice(msg.content, 0, 80)

            true ->
              "📷 Anexo"
          end

        %{
          id: msg.id,
          author_name: (msg.author && msg.author.display_name) || "Iniciado",
          preview: preview
        }
    end
  end

  defp maybe_preload_author(nil), do: nil
  defp maybe_preload_author(msg), do: Repo.preload(msg, :author)

  defp load_role_meta(server_id) do
    ServerMember
    |> where([m], m.server_id == ^server_id)
    |> preload(:role)
    |> Repo.all()
    |> Map.new(fn m ->
      {m.user_id,
       %{
         name: m.role && m.role.name,
         color: m.role && m.role.color_hex,
         nickname: m.nickname,
         server_avatar_url: m.server_avatar_url
       }}
    end)
  end

  defp load_single_role_meta(server_id, user_id) do
    case Communities.get_member(server_id, user_id) do
      %ServerMember{} = m ->
        %{
          name: m.role && m.role.name,
          color: m.role && m.role.color_hex,
          nickname: m.nickname,
          server_avatar_url: m.server_avatar_url
        }

      _ ->
        %{}
    end
  end

  defp order_pair(a, b) when a <= b, do: {a, b}
  defp order_pair(a, b), do: {b, a}

  defp safe_broadcast(topic, event, payload) do
    if Process.whereis(VoxGuild.PubSub) do
      VoxGuildWeb.Endpoint.broadcast(topic, event, payload)
    end
  end
end
