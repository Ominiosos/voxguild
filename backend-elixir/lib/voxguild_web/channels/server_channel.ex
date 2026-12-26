defmodule VoxGuildWeb.ServerChannel do
  use VoxGuildWeb, :channel
  alias VoxGuild.Communities

  @impl true
  def join("server:" <> server_id, _payload, socket) do
    user = socket.assigns.current_user

    if Communities.member?(server_id, user.id) do
      {:ok, assign(socket, :server_id, server_id)}
    else
      {:error, %{reason: "forbidden"}}
    end
  end
end
