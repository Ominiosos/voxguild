defmodule VoxGuildWeb.UserSocket do
  use Phoenix.Socket

  channel "presence:lobby", VoxGuildWeb.PresenceChannel
  channel "server:*", VoxGuildWeb.ServerChannel
  channel "channel:*", VoxGuildWeb.ChatChannel
  channel "dm:*", VoxGuildWeb.DmChannel
  channel "voice:*", VoxGuildWeb.VoiceChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    with {:ok, %{"sub" => user_id}} <- VoxGuild.Token.verify_auth_token(token),
         %{} = user <- VoxGuild.Accounts.get_user_cached(user_id) do
      {:ok, assign(socket, :current_user, user)}
    else
      _ -> :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket), do: "user_socket:#{socket.assigns.current_user.id}"
end
