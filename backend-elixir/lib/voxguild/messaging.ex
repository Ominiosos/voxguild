defmodule VoxGuild.Messaging do
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Communities
  alias VoxGuild.Communities.{Channel, ServerMember}
  alias VoxGuild.Messaging.{DmMessage, DmThread, Message}
  alias VoxGuild.Repo

  # ==============================
  # Server Channel Messages
  # ==============================

  def list_messages(%User{} = user, channel_id, limit \\ 80) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id) do
      roles_by_user = load_role_meta(channel.server_id)

      messages =
        Message
        |> where([m], m.channel_id == ^channel_id)
        |> order_by([m], asc: m.inserted_at)
        |> limit(^limit)
        |> preload(:author)
        |> Repo.all()
        |> Enum.map(fn m -> Message.to_json(m, Map.get(roles_by_user, m.author_id, %{})) end)

      {:ok, messages}
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def create_message(%User{} = user, channel_id, attrs) do
    with %Channel{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id) do
      reply_id = attrs["reply_to_message_id"] || attrs["replyToMessageId"]
      reply_meta = fetch_reply_meta(Message, reply_id)

      changeset =
        %Message{}
        |> Message.changeset(%{
          channel_id: channel_id,
          author_id: user.id,
          content: attrs["content"] || "",
          image_url: attrs["image_url"] || attrs["imageUrl"],
          reply_to_message_id: reply_meta.id,
          reply_to_author_name: reply_meta.author_name,
          reply_to_preview: reply_meta.preview
        })

      with {:ok, msg} <- Repo.insert(changeset) do
        msg = Repo.preload(msg, :author)
        role_meta = load_single_role_meta(channel.server_id, user.id)
        payload = Message.to_json(msg, role_meta)
        safe_broadcast("channel:#{channel_id}", "message_created", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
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
        payload = Message.to_json(updated, role_meta)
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
      safe_broadcast("channel:#{channel_id}", "message_deleted", %{
        id: message_id,
        channelId: channel_id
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

  def list_dm_messages(%User{id: user_id}, thread_id, limit \\ 80) do
    with {:ok, _thread} <- get_dm_thread_for_user(thread_id, user_id) do
      msgs =
        DmMessage
        |> where([m], m.thread_id == ^thread_id)
        |> order_by([m], asc: m.inserted_at)
        |> limit(^limit)
        |> preload(:author)
        |> Repo.all()
        |> Enum.map(&DmMessage.to_json/1)

      {:ok, msgs}
    end
  end

  def create_dm_message(%User{} = user, thread_id, attrs) do
    with {:ok, thread} <- get_dm_thread_for_user(thread_id, user.id) do
      reply_id = attrs["reply_to_message_id"] || attrs["replyToMessageId"]
      reply_meta = fetch_reply_meta(DmMessage, reply_id)
      content = attrs["content"] || ""
      image_url = attrs["image_url"] || attrs["imageUrl"]

      changeset =
        %DmMessage{}
        |> DmMessage.changeset(%{
          thread_id: thread_id,
          author_id: user.id,
          content: content,
          image_url: image_url,
          reply_to_message_id: reply_meta.id,
          reply_to_author_name: reply_meta.author_name,
          reply_to_preview: reply_meta.preview
        })

      with {:ok, msg} <- Repo.insert(changeset) do
        preview = if(String.trim(content) != "", do: String.slice(content, 0, 80), else: "📷 Imagem")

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
          if String.trim(msg.content || "") != "",
            do: String.slice(msg.content, 0, 80),
            else: "📷 Imagem"

        %{
          id: msg.id,
          author_name: msg.author && msg.author.display_name || "Usuário",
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
