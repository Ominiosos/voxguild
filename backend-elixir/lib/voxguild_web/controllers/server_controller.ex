defmodule VoxGuildWeb.ServerController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Communities
  alias VoxGuild.Communities.Server

  def index(conn, _params) do
    servers = Communities.list_user_servers(conn.assigns.current_user)
    json(conn, %{servers: servers})
  end

  def create(conn, params) do
    with {:ok, server} <- Communities.create_server(conn.assigns.current_user, params) do
      {:ok, details} = Communities.get_server_details(server.id, conn.assigns.current_user.id)
      conn |> put_status(:created) |> json(details)
    end
  end

  def update(conn, %{"server_id" => server_id} = params) do
    with {:ok, server_json} <-
           Communities.update_server(conn.assigns.current_user, server_id, params) do
      json(conn, %{server: server_json})
    end
  end

  def leave(conn, %{"server_id" => server_id}) do
    with :ok <- Communities.leave_server(conn.assigns.current_user, server_id) do
      json(conn, %{ok: true})
    end
  end

  def delete(conn, %{"server_id" => server_id}) do
    with :ok <- Communities.delete_server(conn.assigns.current_user, server_id) do
      json(conn, %{ok: true})
    end
  end

  def join(conn, %{"inviteCode" => code}), do: do_join(conn, code)
  def join(conn, %{"invite_code" => code}), do: do_join(conn, code)
  def join(conn, _), do: conn |> put_status(:bad_request) |> json(%{error: "inviteCode required"})

  defp do_join(conn, code) do
    with {:ok, %Server{} = server} <- Communities.join_by_invite(conn.assigns.current_user, code),
         {:ok, details} <- Communities.get_server_details(server.id, conn.assigns.current_user.id) do
      json(conn, details)
    end
  end

  def show(conn, %{"server_id" => server_id}) do
    with {:ok, details} <- Communities.get_server_details(server_id, conn.assigns.current_user.id) do
      json(conn, details)
    end
  end
end
