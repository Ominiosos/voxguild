defmodule VoxGuildWeb.MemberController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Communities

  def assign_role(conn, %{"server_id" => server_id, "user_id" => user_id} = params) do
    role_id = params["roleId"] || params["role_id"]

    with {:ok, member} <- Communities.assign_role(conn.assigns.current_user, server_id, user_id, role_id) do
      json(conn, %{member: member})
    end
  end

  def kick(conn, %{"server_id" => server_id, "user_id" => user_id}) do
    with :ok <- Communities.kick_member(conn.assigns.current_user, server_id, user_id) do
      json(conn, %{ok: true})
    end
  end

  def update_my_profile(conn, %{"server_id" => server_id} = params) do
    with {:ok, member} <- Communities.update_my_server_profile(conn.assigns.current_user, server_id, params) do
      json(conn, %{member: member})
    end
  end
end
