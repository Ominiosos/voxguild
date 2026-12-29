defmodule VoxGuild.Voice do
  @moduledoc """
  Issues short-lived signed WebRTC voice tokens for the Go SFU and broadcasts
  authoritative voice participant events into Phoenix Channels.
  """
  alias VoxGuild.Accounts.User
  alias VoxGuild.Communities
  alias VoxGuild.Communities.Channel
  alias VoxGuild.Messaging
  alias VoxGuild.Token

  def issue_voice_session(%User{} = user, channel_id, request_host \\ nil) do
    with %Channel{type: "VOICE"} = channel <- Communities.get_channel(channel_id),
         %{} = member <- Communities.get_member(channel.server_id, user.id) do
      role_color = member.role && member.role.color_hex

      effective_name =
        case member.nickname do
          n when is_binary(n) and n != "" -> String.trim(n)
          _ -> user.display_name
        end

      effective_name = if effective_name == "", do: user.display_name, else: effective_name

      effective_photo =
        VoxGuild.Security.sign_media_path(member.server_avatar_url || user.photo_url)

      voice_token =
        Token.sign_voice_token(%{
          user_id: user.id,
          server_id: channel.server_id,
          channel_id: channel.id,
          display_name: effective_name,
          avatar_color: user.avatar_color,
          photo_url: effective_photo,
          avatar_frame: user.avatar_frame || "none",
          role_color: role_color
        })

      sfu_ws_url = resolve_sfu_ws_url(request_host)

      {:ok,
       %{
         channelId: channel.id,
         serverId: channel.server_id,
         sfuWsUrl: sfu_ws_url,
         token: voice_token,
         iceServers: build_ice_servers()
       }}
    else
      nil -> {:error, :not_found}
      %Channel{} -> {:error, :not_voice_channel}
      _ -> {:error, :forbidden}
    end
  end

  def issue_dm_voice_session(%User{} = user, thread_id, request_host \\ nil) do
    with {:ok, thread} <- Messaging.get_dm_thread_for_user(thread_id, user.id) do
      dm_voice_channel_id = "dm-#{thread.id}"
      peer_id = if thread.user_a_id == user.id, do: thread.user_b_id, else: thread.user_a_id
      signed_photo = VoxGuild.Security.sign_media_path(user.photo_url)

      voice_token =
        Token.sign_voice_token(%{
          user_id: user.id,
          server_id: "dm",
          channel_id: dm_voice_channel_id,
          display_name: user.display_name,
          avatar_color: user.avatar_color,
          photo_url: signed_photo,
          avatar_frame: user.avatar_frame || "none",
          role_color: "#FFC400"
        })

      sfu_ws_url = resolve_sfu_ws_url(request_host)

      if Process.whereis(VoxGuild.PubSub) do
        ring_payload = %{
          threadId: thread.id,
          channelId: dm_voice_channel_id,
          callerId: user.id,
          callerName: user.display_name,
          callerPhotoUrl: signed_photo,
          targetUserId: peer_id
        }

        VoxGuildWeb.Endpoint.broadcast("dm:#{thread.id}", "dm_call_ringing", ring_payload)
        VoxGuildWeb.Endpoint.broadcast("presence:lobby", "dm_call_ringing", ring_payload)
      end

      {:ok,
       %{
         channelId: dm_voice_channel_id,
         serverId: "dm",
         threadId: thread.id,
         sfuWsUrl: sfu_ws_url,
         token: voice_token,
         iceServers: build_ice_servers()
       }}
    end
  end

  def issue_nettest_session(%User{} = user, request_host \\ nil) do
    test_channel_id = "nettest-#{user.id}-#{System.system_time(:millisecond)}"

    voice_token =
      Token.sign_voice_token(%{
        user_id: user.id,
        server_id: "nettest",
        channel_id: test_channel_id,
        display_name: user.display_name,
        avatar_color: user.avatar_color,
        photo_url: VoxGuild.Security.sign_media_path(user.photo_url),
        avatar_frame: user.avatar_frame || "none",
        role_color: "#FFC400"
      })

    sfu_ws_url = resolve_sfu_ws_url(request_host)

    {:ok,
     %{
       channelId: test_channel_id,
       serverId: "nettest",
       sfuWsUrl: sfu_ws_url,
       token: voice_token,
       iceServers: build_ice_servers()
     }}
  end

  defp build_ice_servers do
    stun_raw =
      Application.get_env(
        :voxguild,
        :stun_urls,
        "stun:stun.l.google.com:19302,stun:stun.cloudflare.com:3478"
      )

    stun_list =
      stun_raw
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))

    base = [%{urls: stun_list}]

    case Application.get_env(:voxguild, :turn_urls, "") |> to_string() |> String.trim() do
      "" ->
        base

      turn_raw ->
        turn_list =
          turn_raw
          |> String.split(",", trim: true)
          |> Enum.map(&String.trim/1)
          |> Enum.reject(&(&1 == ""))

        turn_entry = %{
          urls: turn_list,
          username: Application.get_env(:voxguild, :turn_username, ""),
          credential: Application.get_env(:voxguild, :turn_credential, "")
        }

        base ++ [turn_entry]
    end
  end

  defp resolve_sfu_ws_url(request_host) do
    configured = Application.fetch_env!(:voxguild, :voice_sfu_public_ws_url)

    case URI.parse(configured) do
      %URI{host: h} = uri
      when h in ["localhost", "127.0.0.1"] and is_binary(request_host) and
             request_host not in ["", "localhost", "127.0.0.1"] ->
        URI.to_string(%{uri | host: request_host})

      _ ->
        configured
    end
  end

  def handle_sfu_event(%{"channel_id" => channel_id, "event" => event} = payload) do
    VoxGuildWeb.Endpoint.broadcast("voice:#{channel_id}", "sfu_#{event}", payload)

    case payload["server_id"] do
      "dm" ->
        thread_id = String.replace_prefix(channel_id, "dm-", "")
        VoxGuildWeb.Endpoint.broadcast("dm:#{thread_id}", "voice_room_updated", payload)

      server_id when is_binary(server_id) and server_id != "" ->
        VoxGuildWeb.Endpoint.broadcast("server:#{server_id}", "voice_room_updated", payload)

      _ ->
        :ok
    end

    :ok
  end

  def handle_sfu_event(_), do: {:error, :bad_request}
end
