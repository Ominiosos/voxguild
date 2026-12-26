defmodule VoxGuildWeb.RoleController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Communities
  alias VoxGuild.Communities.ServerRole

  def index(conn, %{"server_id" => server_id}) do
    if Communities.member?(server_id, conn.assigns.current_user.id) do
      roles = Communities.list_roles(server_id)
      json(conn, %{roles: Enum.map(roles, &ServerRole.to_json/1)})
    else
      {:error, :forbidden}
    end
  end

  def create(conn, %{"server_id" => server_id} = params) do
    with {:ok, role} <- Communities.create_role(conn.assigns.current_user, server_id, params) do
      conn |> put_status(:created) |> json(%{role: ServerRole.to_json(role)})
    end
  end
end
