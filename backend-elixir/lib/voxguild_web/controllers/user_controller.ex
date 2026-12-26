defmodule VoxGuildWeb.UserController do
  use VoxGuildWeb, :controller
  alias VoxGuild.{Accounts, Security, Token}
  alias VoxGuild.Accounts.User

  def me(conn, _params) do
    json(conn, %{user: User.self_json(conn.assigns.current_user)})
  end

  def update_me(conn, params) do
    attrs =
      %{}
      |> put_if_present(params, "displayName", "display_name")
      |> put_if_present(params, "display_name", "display_name")
      |> put_if_present(params, "avatarColor", "avatar_color")
      |> put_if_present(params, "avatar_color", "avatar_color")
      |> put_if_present(params, "photoUrl", "photo_url")
      |> put_if_present(params, "photo_url", "photo_url")
      |> put_if_present(params, "bannerColor", "banner_color")
      |> put_if_present(params, "banner_color", "banner_color")
      |> put_if_present(params, "bannerUrl", "banner_url")
      |> put_if_present(params, "banner_url", "banner_url")
      |> put_if_present(params, "bannerStyle", "banner_style")
      |> put_if_present(params, "banner_style", "banner_style")
      |> put_if_present(params, "profileFlag", "profile_flag")
      |> put_if_present(params, "profile_flag", "profile_flag")
      |> put_if_present(params, "avatarFrame", "avatar_frame")
      |> put_if_present(params, "avatar_frame", "avatar_frame")
      |> put_if_present(params, "bio", "bio")
      |> put_if_present(params, "pronouns", "pronouns")
      |> put_if_present(params, "statusEmoji", "status_emoji")
      |> put_if_present(params, "status_emoji", "status_emoji")
      |> put_if_present(params, "customStatus", "custom_status")
      |> put_if_present(params, "custom_status", "custom_status")
      |> put_if_present(params, "status", "status")
      |> put_if_present(params, "allowDms", "allow_dms")
      |> put_if_present(params, "allow_dms", "allow_dms")

    with {:ok, user} <- Accounts.update_profile(conn.assigns.current_user, attrs) do
      json(conn, %{user: User.self_json(user)})
    end
  end

  def change_password(conn, params) do
    current_pw = params["currentPassword"] || params["current_password"] || ""
    new_pw = params["newPassword"] || params["new_password"] || ""

    with {:ok, updated} <- Accounts.change_password(conn.assigns.current_user, current_pw, new_pw) do
      # Revoke old token JTI and issue a fresh rotated session JWT
      if claims = conn.assigns[:auth_claims] do
        Security.revoke_token(claims["jti"], claims["exp"])
      end

      fresh_token = Token.sign_auth_token(updated.id)
      json(conn, %{ok: true, token: fresh_token, user: User.self_json(updated)})
    end
  end

  def search(conn, params) do
    users = Accounts.search_users(params["q"] || "", conn.assigns.current_user.id)
    json(conn, %{users: Enum.map(users, &User.public_json/1)})
  end

  defp put_if_present(acc, params, from, to) do
    if Map.has_key?(params, from), do: Map.put(acc, to, params[from]), else: acc
  end
end
