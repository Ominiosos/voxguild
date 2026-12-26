defmodule VoxGuildWeb.ChannelController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Communities
  alias VoxGuild.Communities.Channel

  def create(conn, %{"server_id" => server_id} = params) do
    with {:ok, channel} <- Communities.create_channel(conn.assigns.current_user, server_id, params) do
      conn |> put_status(:created) |> json(%{channel: Channel.to_json(channel)})
    end
  end
end
