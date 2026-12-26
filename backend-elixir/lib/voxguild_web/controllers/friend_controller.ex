defmodule VoxGuildWeb.FriendController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Friends

  def index(conn, _params) do
    user = conn.assigns.current_user
    json(conn, Friends.list_overview(user))
  end

  def create_request(conn, params) do
    user = conn.assigns.current_user

    with {:ok, result} <- Friends.send_request(user, params) do
      conn |> put_status(:created) |> json(result)
    end
  end

  def accept(conn, %{"id" => friendship_id}) do
    user = conn.assigns.current_user

    with {:ok, entry} <- Friends.accept_request(user, friendship_id) do
      json(conn, %{entry: entry})
    end
  end

  def delete(conn, %{"id" => friendship_id}) do
    user = conn.assigns.current_user

    with :ok <- Friends.remove_or_decline(user, friendship_id) do
      json(conn, %{deleted: true, id: friendship_id})
    end
  end

  def block(conn, params) do
    user = conn.assigns.current_user
    target_id = to_string(params["userId"] || params["user_id"] || "")

    with {:ok, entry} <- Friends.block_user(user, target_id) do
      json(conn, %{entry: entry})
    end
  end
end
