defmodule VoxGuildWeb.AuthController do
  use VoxGuildWeb, :controller
  alias VoxGuild.{Accounts, Token}
  alias VoxGuild.Accounts.User

  def register(conn, params) do
    attrs = %{
      "email" => params["email"],
      "password" => params["password"],
      "display_name" => params["displayName"] || params["display_name"],
      "handle" => params["handle"],
      "avatar_color" => params["avatarColor"] || params["avatar_color"] || "#5865F2"
    }

    with {:ok, user} <- Accounts.register_user(attrs) do
      token = Token.sign_auth_token(user.id)

      conn
      |> put_status(:created)
      |> json(%{token: token, user: User.self_json(user)})
    end
  end

  def login(conn, %{"email" => email, "password" => password}) do
    with {:ok, user} <- Accounts.authenticate_user(email, password) do
      token = Token.sign_auth_token(user.id)
      json(conn, %{token: token, user: User.self_json(user)})
    end
  end

  def login(conn, _params) do
    conn |> put_status(:bad_request) |> json(%{error: "E-mail/usuário e senha são obrigatórios."})
  end

  def refresh(conn, _params) do
    user = conn.assigns.current_user
    token = Token.sign_auth_token(user.id)
    json(conn, %{token: token, user: User.self_json(user)})
  end

  def logout(conn, _params) do
    claims = conn.assigns[:auth_claims] || %{}
    user = conn.assigns[:current_user]

    VoxGuild.Security.revoke_token(claims["jti"], claims["exp"])

    if user && Process.whereis(VoxGuild.PubSub) do
      VoxGuildWeb.Endpoint.broadcast("user_socket:#{user.id}", "disconnect", %{})
    end

    json(conn, %{ok: true, revoked: true})
  end
end
