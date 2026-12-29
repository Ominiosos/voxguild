defmodule VoxGuild.Communities do
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Communities.{Channel, Server, ServerMember, ServerRole}
  alias VoxGuild.Repo

  def list_user_servers(%User{id: user_id}) do
    servers =
      Server
      |> join(:inner, [s], m in ServerMember, on: m.server_id == s.id and m.user_id == ^user_id)
      |> order_by([s], asc: s.inserted_at)
      |> Repo.all()

    case servers do
      [] ->
        []

      _ ->
        server_ids = Enum.map(servers, & &1.id)

        counts_by_id =
          from(m in ServerMember,
            where: m.server_id in ^server_ids,
            group_by: m.server_id,
            select: {m.server_id, count(m.id)}
          )
          |> Repo.all()
          |> Map.new()

        Enum.map(servers, fn s ->
          Server.to_json(s, Map.get(counts_by_id, s.id, 1))
        end)
    end
  end

  def get_server(server_id), do: Repo.get(Server, server_id)

  def get_member(server_id, user_id) do
    ServerMember
    |> where([m], m.server_id == ^server_id and m.user_id == ^user_id)
    |> preload([:user, :role])
    |> Repo.one()
  end

  def member?(server_id, user_id) do
    ServerMember
    |> where([m], m.server_id == ^server_id and m.user_id == ^user_id)
    |> Repo.exists?()
  end

  defp parallel_db_enabled? do
    VoxGuild.Repo.__adapter__() != Ecto.Adapters.SQLite3
  end

  def get_server_details(server_id, user_id) do
    {server, is_member, channels, roles, raw_members} =
      if parallel_db_enabled?() do
        t_server = Task.async(fn -> Repo.get(Server, server_id) end)
        t_member = Task.async(fn -> member?(server_id, user_id) end)
        t_channels = Task.async(fn -> list_channels(server_id) end)
        t_roles = Task.async(fn -> list_roles(server_id) end)

        t_members =
          Task.async(fn ->
            ServerMember
            |> where([m], m.server_id == ^server_id)
            |> preload([:user, :role])
            |> order_by([m], asc: m.inserted_at)
            |> Repo.all()
          end)

        {
          Task.await(t_server, 15_000),
          Task.await(t_member, 15_000),
          Task.await(t_channels, 15_000),
          Task.await(t_roles, 15_000),
          Task.await(t_members, 15_000)
        }
      else
        srv = Repo.get(Server, server_id)
        mem_ok = if srv, do: member?(server_id, user_id), else: false
        chs = if mem_ok, do: list_channels(server_id), else: []
        rls = if mem_ok, do: list_roles(server_id), else: []

        mems =
          if mem_ok do
            ServerMember
            |> where([m], m.server_id == ^server_id)
            |> preload([:user, :role])
            |> order_by([m], asc: m.inserted_at)
            |> Repo.all()
          else
            []
          end

        {srv, mem_ok, chs, rls, mems}
      end

    with %Server{} = server <- server,
         true <- is_member do
      members =
        raw_members
        |> Enum.map(&ServerMember.to_json(&1, server.owner_id, user_id))
        |> Enum.sort_by(fn m -> {-m.rolePriority, String.downcase(m.displayName)} end)

      voice_rooms =
        if Process.whereis(VoxGuildWeb.Presence) do
          channels
          |> Enum.filter(&(&1.type == "VOICE"))
          |> Map.new(fn ch ->
            peers =
              VoxGuildWeb.Presence.list("voice:#{ch.id}")
              |> Enum.map(fn {_uid, %{metas: [meta | _]}} -> meta end)

            {ch.id, peers}
          end)
        else
          %{}
        end

      {:ok,
       %{
         server: Server.to_json(server, length(members)),
         channels: Enum.map(channels, &Channel.to_json/1),
         roles: Enum.map(roles, &ServerRole.to_json/1),
         members: members,
         voiceRooms: voice_rooms
       }}
    else
      _ -> {:error, :not_found}
    end
  end

  def create_server(%User{} = owner, attrs) do
    name = (attrs["name"] || "") |> String.trim()
    initials = derive_initials(attrs["icon_initials"] || attrs["iconInitials"], name)
    color = attrs["accent_color"] || attrs["accentColor"] || "#FFC400"
    invite = (attrs["invite_code"] || attrs["inviteCode"] || generate_invite_code()) |> String.upcase()
    icon_url = attrs["icon_url"] || attrs["iconUrl"]
    banner_url = attrs["banner_url"] || attrs["bannerUrl"]

    Repo.transaction(fn ->
      {:ok, server} =
        %Server{}
        |> Server.changeset(%{
          name: name,
          description: attrs["description"],
          icon_initials: initials,
          accent_color: color,
          invite_code: invite,
          icon_url: icon_url,
          banner_url: banner_url,
          owner_id: owner.id
        })
        |> Repo.insert()
        |> unwrap_or_rollback()

      {:ok, founder_role} =
        %ServerRole{}
        |> ServerRole.changeset(%{
          server_id: server.id,
          name: "Grão-Mestre",
          color_hex: "#FFC400",
          priority: 100,
          can_manage_channels: true,
          can_manage_roles: true,
          can_moderate_messages: true,
          can_kick_members: true,
          default_role: false
        })
        |> Repo.insert()
        |> unwrap_or_rollback()

      {:ok, _mod_role} =
        %ServerRole{}
        |> ServerRole.changeset(%{
          server_id: server.id,
          name: "Inquisidor",
          color_hex: "#5612AF",
          priority: 50,
          can_manage_channels: true,
          can_manage_roles: false,
          can_moderate_messages: true,
          can_kick_members: true,
          default_role: false
        })
        |> Repo.insert()
        |> unwrap_or_rollback()

      {:ok, _member_role} =
        %ServerRole{}
        |> ServerRole.changeset(%{
          server_id: server.id,
          name: "Iniciado",
          color_hex: "#B8C3D9",
          priority: 10,
          default_role: true
        })
        |> Repo.insert()
        |> unwrap_or_rollback()

      {:ok, _membership} =
        %ServerMember{}
        |> ServerMember.changeset(%{
          server_id: server.id,
          user_id: owner.id,
          role_id: founder_role.id
        })
        |> Repo.insert()
        |> unwrap_or_rollback()

      unless attrs["skip_default_channels"] do
        %Channel{}
        |> Channel.changeset(%{
          server_id: server.id,
          name: "altar-geral",
          type: "TEXT",
          category: "CÂMARAS DE TEXTO",
          topic: "Conspirações abertas e comunicados do santuário #{server.name}",
          position: 0,
          created_by: owner.id
        })
        |> Repo.insert!()

        %Channel{}
        |> Channel.changeset(%{
          server_id: server.id,
          name: "mesa-de-dados",
          type: "TEXT",
          category: "CÂMARAS DE TEXTO",
          topic: "Use /roll 1d20+4, /vtm 6 2 ou /omen para testar sua sorte",
          position: 1,
          created_by: owner.id
        })
        |> Repo.insert!()

        %Channel{}
        |> Channel.changeset(%{
          server_id: server.id,
          name: "Cripta de Voz",
          type: "VOICE",
          category: "RITUAIS DE VOZ",
          topic: "Sussurros à meia-noite com áudio P2P direto",
          position: 2,
          created_by: owner.id
        })
        |> Repo.insert!()
      end

      server
    end)
  end

  def update_server(%User{} = user, server_id, attrs) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- has_permission?(server, user.id, :can_manage_channels) do
      name =
        if Map.has_key?(attrs, "name"),
          do: String.trim(to_string(attrs["name"] || server.name)),
          else: server.name

      initials =
        cond do
          Map.has_key?(attrs, "iconInitials") or Map.has_key?(attrs, "icon_initials") ->
            derive_initials(attrs["iconInitials"] || attrs["icon_initials"], name)

          name != server.name ->
            derive_initials("", name)

          true ->
            server.icon_initials
        end

      changes = %{
        name: name,
        icon_initials: initials,
        description: Map.get(attrs, "description", server.description),
        accent_color: attrs["accentColor"] || attrs["accent_color"] || server.accent_color
      }

      changes =
        cond do
          Map.has_key?(attrs, "iconUrl") -> Map.put(changes, :icon_url, attrs["iconUrl"])
          Map.has_key?(attrs, "icon_url") -> Map.put(changes, :icon_url, attrs["icon_url"])
          true -> changes
        end

      changes =
        cond do
          Map.has_key?(attrs, "bannerUrl") -> Map.put(changes, :banner_url, attrs["bannerUrl"])
          Map.has_key?(attrs, "banner_url") -> Map.put(changes, :banner_url, attrs["banner_url"])
          true -> changes
        end

      with {:ok, updated} <- server |> Server.update_changeset(changes) |> Repo.update() do
        count = Repo.aggregate(from(m in ServerMember, where: m.server_id == ^updated.id), :count, :id)
        payload = Server.to_json(updated, count)
        broadcast_server(server_id, "server_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def leave_server(%User{} = user, server_id) do
    with %Server{} = server <- Repo.get(Server, server_id),
         %ServerMember{} = member <- get_member(server_id, user.id) do
      if server.owner_id == user.id do
        {:error, :owner_cannot_leave}
      else
        with {:ok, _} <- Repo.delete(member) do
          broadcast_server(server_id, "member_kicked", %{serverId: server_id, userId: user.id})
          :ok
        end
      end
    else
      nil -> {:error, :not_found}
    end
  end

  def delete_server(%User{} = user, server_id) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- server.owner_id == user.id,
         {:ok, _} <- Repo.delete(server) do
      broadcast_server(server_id, "server_deleted", %{serverId: server_id})
      :ok
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def join_by_invite(%User{} = user, code) when is_binary(code) do
    normalized = code |> String.trim() |> String.upcase()

    case Repo.get_by(Server, invite_code: normalized) do
      nil ->
        {:error, :invite_not_found}

      %Server{} = server ->
        case get_member(server.id, user.id) do
          %ServerMember{} ->
            {:ok, server}

          nil ->
            default_role =
              Repo.one(
                from r in ServerRole,
                  where: r.server_id == ^server.id and r.default_role == true,
                  limit: 1
              )

            with {:ok, member} <-
                   %ServerMember{}
                   |> ServerMember.changeset(%{
                     server_id: server.id,
                     user_id: user.id,
                     role_id: default_role && default_role.id
                   })
                   |> Repo.insert() do
              full_member = Repo.preload(member, [:user, :role])
              broadcast_server(server.id, "member_joined", ServerMember.to_json(full_member, server.owner_id))
              {:ok, server}
            end
        end
    end
  end

  def list_channels(server_id) do
    Channel
    |> where([c], c.server_id == ^server_id)
    |> order_by([c], asc: c.position, asc: c.inserted_at)
    |> Repo.all()
  end

  def get_channel(channel_id), do: Repo.get(Channel, channel_id)

  def create_channel(%User{} = user, server_id, attrs) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- has_permission?(server, user.id, :can_manage_channels) do
      next_pos =
        Repo.aggregate(from(c in Channel, where: c.server_id == ^server_id), :count, :id)

      type = (attrs["type"] || "TEXT") |> to_string() |> String.upcase() |> String.trim()
      default_cat = if type == "VOICE", do: "RITUAIS DE VOZ", else: "CÂMARAS DE TEXTO"
      raw_cat = to_string(attrs["category"] || "") |> String.trim()

      changeset =
        %Channel{}
        |> Channel.changeset(%{
          server_id: server_id,
          name: attrs["name"],
          type: type,
          topic: attrs["topic"],
          category: if(raw_cat != "", do: raw_cat, else: default_cat),
          slowmode_seconds: parse_priority(attrs["slowmodeSeconds"] || attrs["slowmode_seconds"], 0),
          position: next_pos,
          created_by: user.id
        })

      with {:ok, channel} <- Repo.insert(changeset) do
        broadcast_server(server_id, "channel_created", Channel.to_json(channel))
        {:ok, channel}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def update_channel(%User{} = user, channel_id, attrs) do
    with %Channel{} = channel <- Repo.get(Channel, channel_id),
         %Server{} = server <- Repo.get(Server, channel.server_id),
         true <- has_permission?(server, user.id, :can_manage_channels) do
      changes = %{
        name: Map.get(attrs, "name", channel.name),
        topic: Map.get(attrs, "topic", channel.topic),
        category: Map.get(attrs, "category", channel.category),
        slowmode_seconds:
          parse_priority(
            attrs["slowmodeSeconds"] || attrs["slowmode_seconds"],
            channel.slowmode_seconds || 0
          ),
        position: parse_priority(attrs["position"], channel.position || 0)
      }

      with {:ok, updated} <- channel |> Channel.update_changeset(changes) |> Repo.update() do
        payload = Channel.to_json(updated)
        broadcast_server(server.id, "channel_updated", payload)
        {:ok, updated}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def delete_channel(%User{} = user, channel_id) do
    with %Channel{} = channel <- Repo.get(Channel, channel_id),
         %Server{} = server <- Repo.get(Server, channel.server_id),
         true <- has_permission?(server, user.id, :can_manage_channels) do
      count = Repo.aggregate(from(c in Channel, where: c.server_id == ^server.id), :count, :id)

      if count <= 1 do
        {:error, :cannot_delete_last_channel}
      else
        with {:ok, _} <- Repo.delete(channel) do
          broadcast_server(server.id, "channel_deleted", %{
            id: channel_id,
            serverId: server.id
          })

          :ok
        end
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def list_roles(server_id) do
    ServerRole
    |> where([r], r.server_id == ^server_id)
    |> order_by([r], desc: r.priority, asc: r.name)
    |> Repo.all()
  end

  def create_role(%User{} = user, server_id, attrs) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- has_permission?(server, user.id, :can_manage_roles) do
      is_owner = server.owner_id == user.id
      actor_prio = actor_priority(server, user.id)
      req_prio = parse_priority(attrs["priority"], 20)

      if not is_owner and req_prio >= actor_prio do
        {:error, :forbidden}
      else
        changeset =
          %ServerRole{}
          |> ServerRole.changeset(%{
            server_id: server_id,
            name: attrs["name"],
            color_hex: attrs["color_hex"] || attrs["colorHex"] || "#FFC400",
            priority: req_prio,
            can_manage_channels:
              truthy?(attrs["can_manage_channels"] || attrs["canManageChannels"]) and
                has_permission?(server, user.id, :can_manage_channels),
            can_manage_roles:
              truthy?(attrs["can_manage_roles"] || attrs["canManageRoles"]) and
                has_permission?(server, user.id, :can_manage_roles),
            can_moderate_messages:
              truthy?(attrs["can_moderate_messages"] || attrs["canModerateMessages"]) and
                has_permission?(server, user.id, :can_moderate_messages),
            can_kick_members:
              truthy?(attrs["can_kick_members"] || attrs["canKickMembers"]) and
                has_permission?(server, user.id, :can_kick_members),
            default_role: false
          })

        with {:ok, role} <- Repo.insert(changeset) do
          broadcast_server(server_id, "role_created", ServerRole.to_json(role))
          {:ok, role}
        end
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  def list_members(server_id, owner_id \\ nil, viewer_user_id \\ nil) do
    owner_id =
      owner_id ||
        case Repo.get(Server, server_id) do
          %Server{owner_id: oid} -> oid
          nil -> nil
        end

    ServerMember
    |> where([m], m.server_id == ^server_id)
    |> preload([:user, :role])
    |> Repo.all()
    |> Enum.map(&ServerMember.to_json(&1, owner_id, viewer_user_id))
    |> Enum.sort_by(fn m -> {-m.rolePriority, String.downcase(m.displayName)} end)
  end

  def assign_role(%User{} = actor, server_id, target_user_id, role_id) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- has_permission?(server, actor.id, :can_manage_roles),
         %ServerMember{} = target <- get_member(server_id, target_user_id),
         %ServerRole{server_id: ^server_id} = new_role <- Repo.get(ServerRole, role_id),
         true <- can_manage_target_role?(server, actor.id, target, new_role) do
      with {:ok, updated} <- target |> ServerMember.changeset(%{role_id: role_id}) |> Repo.update() do
        full = Repo.preload(updated, [:user, :role], force: true)
        payload = ServerMember.to_json(full, server.owner_id)
        broadcast_server(server_id, "member_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
      _ -> {:error, :bad_request}
    end
  end

  def update_my_server_profile(%User{} = user, server_id, attrs) do
    with %Server{} = server <- Repo.get(Server, server_id),
         %ServerMember{} = member <- get_member(server_id, user.id) do
      normalized = %{}

      normalized =
        if Map.has_key?(attrs, "nickname"),
          do: Map.put(normalized, :nickname, attrs["nickname"]),
          else: normalized

      normalized =
        cond do
          Map.has_key?(attrs, "serverAvatarUrl") ->
            Map.put(normalized, :server_avatar_url, attrs["serverAvatarUrl"])

          Map.has_key?(attrs, "server_avatar_url") ->
            Map.put(normalized, :server_avatar_url, attrs["server_avatar_url"])

          true ->
            normalized
        end

      normalized =
        cond do
          Map.has_key?(attrs, "serverBannerUrl") ->
            Map.put(normalized, :server_banner_url, attrs["serverBannerUrl"])

          Map.has_key?(attrs, "server_banner_url") ->
            Map.put(normalized, :server_banner_url, attrs["server_banner_url"])

          true ->
            normalized
        end

      with {:ok, updated} <- member |> ServerMember.server_profile_changeset(normalized) |> Repo.update() do
        full = Repo.preload(updated, [:user, :role], force: true)
        payload = ServerMember.to_json(full, server.owner_id)
        broadcast_server(server_id, "member_updated", payload)
        {:ok, payload}
      end
    else
      nil -> {:error, :not_found}
    end
  end

  def kick_member(%User{} = actor, server_id, target_user_id) do
    with %Server{} = server <- Repo.get(Server, server_id),
         true <- has_permission?(server, actor.id, :can_kick_members),
         true <- target_user_id != server.owner_id and target_user_id != actor.id,
         %ServerMember{} = target <- get_member(server_id, target_user_id),
         true <- can_act_on_member?(server, actor.id, target),
         {:ok, _} <- Repo.delete(target) do
      broadcast_server(server_id, "member_kicked", %{serverId: server_id, userId: target_user_id})
      evict_kicked_user_realtime(server_id, target_user_id)
      :ok
    else
      nil -> {:error, :not_found}
      false -> {:error, :forbidden}
    end
  end

  defp actor_priority(%Server{owner_id: owner_id}, user_id) when owner_id == user_id, do: 1_000_000

  defp actor_priority(%Server{id: server_id}, user_id) do
    case get_member(server_id, user_id) do
      %ServerMember{role: %ServerRole{priority: p}} when is_integer(p) -> p
      _ -> 0
    end
  end

  defp member_priority(%Server{owner_id: owner_id}, %ServerMember{user_id: uid})
       when owner_id == uid,
       do: 1_000_000

  defp member_priority(_server, %ServerMember{role: %ServerRole{priority: p}})
       when is_integer(p),
       do: p

  defp member_priority(_server, _), do: 0

  defp can_act_on_member?(%Server{owner_id: owner_id}, actor_id, _target)
       when owner_id == actor_id,
       do: true

  defp can_act_on_member?(%Server{} = server, actor_id, %ServerMember{} = target) do
    actor_priority(server, actor_id) > member_priority(server, target)
  end

  defp can_manage_target_role?(%Server{owner_id: owner_id}, actor_id, _target, _new_role)
       when owner_id == actor_id,
       do: true

  defp can_manage_target_role?(
         %Server{} = server,
         actor_id,
         %ServerMember{} = target,
         %ServerRole{priority: new_prio}
       ) do
    actor_prio = actor_priority(server, actor_id)
    target_prio = member_priority(server, target)
    actor_prio > target_prio and actor_prio > new_prio
  end

  defp parse_priority(v, _default) when is_integer(v), do: v

  defp parse_priority(v, default) when is_binary(v) do
    case Integer.parse(String.trim(v)) do
      {n, ""} -> n
      _ -> default
    end
  end

  defp parse_priority(_, default), do: default

  defp evict_kicked_user_realtime(server_id, target_user_id) do
    if Process.whereis(VoxGuild.PubSub) do
      VoxGuildWeb.Endpoint.broadcast("user_socket:#{target_user_id}", "disconnect", %{})
    end

    Task.start(fn ->
      base_url = Application.get_env(:voxguild, :voice_sfu_internal_url, "http://localhost:7880")
      secret = Application.get_env(:voxguild, :internal_shared_secret, "")
      url = String.to_charlist("#{String.trim_trailing(base_url, "/")}/internal/evict")
      body = Jason.encode!(%{server_id: server_id, user_id: target_user_id})

      headers = [
        {~c"x-vox-internal-secret", String.to_charlist(secret)}
      ]

      :httpc.request(
        :post,
        {url, headers, ~c"application/json", body},
        [{:timeout, 2500}, {:connect_timeout, 1500}],
        []
      )
    end)
  end

  def has_permission?(%Server{owner_id: owner_id}, user_id, _perm) when owner_id == user_id, do: true

  def has_permission?(%Server{id: server_id}, user_id, perm) do
    case get_member(server_id, user_id) do
      %ServerMember{role: %ServerRole{} = role} ->
        case perm do
          :can_manage_channels -> role.can_manage_channels
          :can_manage_roles -> role.can_manage_roles
          :can_moderate_messages -> role.can_moderate_messages
          :can_kick_members -> role.can_kick_members
          _ -> false
        end

      _ ->
        false
    end
  end

  defp broadcast_server(server_id, event, payload) do
    if Process.whereis(VoxGuild.PubSub) do
      VoxGuildWeb.Endpoint.broadcast("server:#{server_id}", event, payload)
    end
  end

  defp unwrap_or_rollback({:ok, val}), do: {:ok, val}
  defp unwrap_or_rollback({:error, cs}), do: Repo.rollback(cs)

  defp generate_invite_code do
    alphabet = ~c"ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    for _ <- 1..6, into: "", do: <<Enum.random(alphabet)>>
  end

  defp derive_initials(nil, name), do: derive_initials("", name)

  defp derive_initials(raw, name) do
    trimmed = String.trim(raw)

    if trimmed != "" do
      trimmed |> String.slice(0, 3) |> String.upcase()
    else
      name
      |> String.split(~r/\s+/, trim: true)
      |> Enum.take(2)
      |> Enum.map_join("", &String.first/1)
      |> case do
        "" -> "BR"
        s -> String.upcase(s)
      end
    end
  end

  defp truthy?(v) when v in [true, "true", 1, "1"], do: true
  defp truthy?(_), do: false
end
