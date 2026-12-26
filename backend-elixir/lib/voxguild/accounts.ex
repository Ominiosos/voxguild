defmodule VoxGuild.Accounts do
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Repo

  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> Repo.insert()
  end

  def authenticate_user(identifier, password)
      when is_binary(identifier) and is_binary(password) do
    normalized = identifier |> String.trim() |> String.downcase()

    user =
      if String.contains?(normalized, "@") and not String.starts_with?(normalized, "@") do
        Repo.get_by(User, email: normalized)
      else
        handle = String.trim_leading(normalized, "@")
        Repo.get_by(User, handle: handle) || Repo.get_by(User, email: normalized)
      end

    cond do
      user && Pbkdf2.verify_pass(password, user.password_hash) ->
        {:ok, user}

      user ->
        {:error, :invalid_credentials}

      true ->
        Pbkdf2.no_user_verify()
        {:error, :invalid_credentials}
    end
  end

  def get_user(id) when is_binary(id), do: Repo.get(User, id)

  def get_user_by_handle(handle) when is_binary(handle) do
    cleaned = handle |> String.trim() |> String.trim_leading("@") |> String.downcase()
    Repo.get_by(User, handle: cleaned)
  end

  def search_users(query, exclude_id \\ nil) do
    trimmed =
      (query || "")
      |> to_string()
      |> String.trim()
      |> String.trim_leading("@")
      |> String.downcase()

    # Prevent full user-directory scraping via empty or 1-char wildcard queries
    if String.length(trimmed) < 2 or String.length(trimmed) > 64 do
      []
    else
      escaped =
        trimmed
        |> String.replace("\\", "\\\\")
        |> String.replace("%", "\\%")
        |> String.replace("_", "\\_")

      pattern = "%#{escaped}%"

      User
      |> where(
        [u],
        fragment("lower(?) LIKE ? ESCAPE '\\'", u.handle, ^pattern) or
          fragment("lower(?) LIKE ? ESCAPE '\\'", u.display_name, ^pattern)
      )
      |> maybe_exclude(exclude_id)
      |> limit(20)
      |> order_by([u], asc: u.display_name)
      |> Repo.all()
    end
  end

  defp maybe_exclude(q, nil), do: q
  defp maybe_exclude(q, id), do: where(q, [u], u.id != ^id)

  def update_profile(%User{} = user, attrs) do
    with {:ok, updated} <- user |> User.profile_changeset(attrs) |> Repo.update() do
      if Process.whereis(VoxGuild.PubSub) do
        Phoenix.PubSub.broadcast(
          VoxGuild.PubSub,
          "presence:lobby",
          {:user_updated, User.public_json(updated)}
        )
      end

      {:ok, updated}
    end
  end

  def change_password(%User{} = user, current_password, new_password)
      when is_binary(current_password) and is_binary(new_password) do
    if Pbkdf2.verify_pass(current_password, user.password_hash) do
      user
      |> User.password_changeset(%{"password" => new_password})
      |> Repo.update()
    else
      {:error, :invalid_current_password}
    end
  end

  def change_password(_user, _, _), do: {:error, :invalid_current_password}
end
