defmodule VoxGuildWeb.VoiceChannel do
  use VoxGuildWeb, :channel
  alias VoxGuild.Communities
  alias VoxGuild.Messaging
  alias VoxGuildWeb.Presence

  @impl true
  def join("voice:dm-" <> thread_id, payload, socket) do
    user = socket.assigns.current_user
    channel_id = "dm-#{thread_id}"

    case Messaging.get_dm_thread_for_user(thread_id, user.id) do
      {:ok, _thread} ->
        effective_photo = VoxGuild.Security.sign_media_path(user.photo_url)

        socket =
          socket
          |> assign(:channel_id, channel_id)
          |> assign(:server_id, "dm")
          |> assign(:dm_thread_id, thread_id)
          |> assign(:effective_name, user.display_name)
          |> assign(:effective_photo, effective_photo)
          |> assign(:avatar_frame, user.avatar_frame || "none")
          |> assign(:role_color, "#FFC400")
          |> assign(:initial_muted, payload["muted"] == true)
          |> assign(:initial_ptt, payload["pttMode"] == true)

        send(self(), :after_join)
        {:ok, socket}

      _ ->
        {:error, %{reason: "forbidden"}}
    end
  end

  def join("voice:" <> channel_id, payload, socket) do
    user = socket.assigns.current_user

    with %{} = channel <- Communities.get_channel(channel_id),
         true <- channel.type == "VOICE",
         %{} = member <- Communities.get_member(channel.server_id, user.id) do
      effective_name =
        case member.nickname do
          n when is_binary(n) and n != "" -> String.trim(n)
          _ -> user.display_name
        end

      effective_photo =
        VoxGuild.Security.sign_media_path(member.server_avatar_url || user.photo_url)

      socket =
        socket
        |> assign(:channel_id, channel_id)
        |> assign(:server_id, channel.server_id)
        |> assign(:effective_name, if(effective_name == "", do: user.display_name, else: effective_name))
        |> assign(:effective_photo, effective_photo)
        |> assign(:avatar_frame, user.avatar_frame || "none")
        |> assign(:role_color, member.role && member.role.color_hex)
        |> assign(:initial_muted, payload["muted"] == true)
        |> assign(:initial_ptt, payload["pttMode"] == true)

      send(self(), :after_join)
      {:ok, socket}
    else
      _ -> {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_info(:after_join, socket) do
    user = socket.assigns.current_user

    {:ok, _} =
      Presence.track(socket, user.id, %{
        userId: user.id,
        displayName: socket.assigns[:effective_name] || user.display_name,
        avatarColor: user.avatar_color,
        photoUrl: socket.assigns[:effective_photo],
        avatarFrame: socket.assigns[:avatar_frame] || user.avatar_frame || "none",
        roleColor: socket.assigns.role_color,
        muted: socket.assigns.initial_muted,
        deafened: false,
        speaking: false,
        pttMode: socket.assigns.initial_ptt,
        cameraOn: false,
        screenSharing: false,
        audioLevel: 0,
        seatIndex: nil,
        joinedAt: System.system_time(:second)
      })

    push(socket, "presence_state", Presence.list(socket))
    broadcast_room_summary(socket)
    {:noreply, socket}
  end

  @impl true
  def handle_in("voice_state", payload, socket) do
    user = socket.assigns.current_user

    Presence.update(socket, user.id, fn meta ->
      meta
      |> maybe_put(:muted, payload["muted"])
      |> maybe_put(:deafened, payload["deafened"])
      |> maybe_put(:speaking, payload["speaking"])
      |> maybe_put(:pttMode, payload["pttMode"])
      |> maybe_put(:cameraOn, payload["cameraOn"])
      |> maybe_put(:screenSharing, payload["screenSharing"])
      |> maybe_put(:audioLevel, payload["audioLevel"])
      |> maybe_put(:seatIndex, payload["seatIndex"])
    end)

    broadcast!(socket, "participant_state", %{
      userId: user.id,
      muted: payload["muted"],
      deafened: payload["deafened"],
      speaking: payload["speaking"],
      pttMode: payload["pttMode"],
      cameraOn: payload["cameraOn"],
      screenSharing: payload["screenSharing"],
      audioLevel: payload["audioLevel"],
      seatIndex: payload["seatIndex"]
    })

    broadcast_room_summary(socket)
    {:noreply, socket}
  end

  @impl true
  def handle_in("room_activity", payload, socket) do
    user = socket.assigns.current_user

    if payload["kind"] == "seat_select" do
      seat = payload["seatIndex"]

      Presence.update(socket, user.id, fn meta ->
        Map.put(meta, :seatIndex, seat)
      end)
    end

    broadcast!(socket, "room_activity", %{
      fromUserId: user.id,
      displayName: socket.assigns[:effective_name] || user.display_name,
      kind: payload["kind"],
      seatIndex: payload["seatIndex"],
      data: payload["data"]
    })

    {:noreply, socket}
  end

  @impl true
  def handle_in("signal", payload, socket) do
    user = socket.assigns.current_user

    broadcast_from!(socket, "signal", %{
      fromUserId: user.id,
      toUserId: payload["toUserId"],
      type: payload["type"],
      data: payload["data"]
    })

    {:noreply, socket}
  end

  @impl true
  def terminate(_reason, socket) do
    if user = socket.assigns[:current_user] do
      Presence.untrack(socket, user.id)
    end

    broadcast_room_summary(socket)
    :ok
  end

  defp broadcast_room_summary(socket) do
    server_id = socket.assigns[:server_id]
    channel_id = socket.assigns[:channel_id]

    if server_id && channel_id do
      participants =
        Presence.list("voice:#{channel_id}")
        |> Enum.map(fn {_uid, %{metas: [meta | _]}} -> meta end)

      topic =
        if server_id == "dm" and is_binary(socket.assigns[:dm_thread_id]) do
          "dm:#{socket.assigns[:dm_thread_id]}"
        else
          "server:#{server_id}"
        end

      VoxGuildWeb.Endpoint.broadcast(topic, "voice_room_updated", %{
        channelId: channel_id,
        serverId: server_id,
        participants: participants
      })
    end
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, val), do: Map.put(map, key, val)
end
