defmodule VoxGuild.Accounts.User do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_statuses ~w(ONLINE IDLE DND OFFLINE)
  @valid_frames ~w(none neon gold emerald crimson cyber prism)
  @valid_banner_styles ~w(solid aurora synthwave cybergrid ember ocean flag_backdrop)

  schema "users" do
    field :email, :string
    field :password, :string, virtual: true, redact: true
    field :password_hash, :string, redact: true
    field :display_name, :string
    field :handle, :string
    field :avatar_color, :string, default: "#5865F2"
    field :photo_url, :string
    field :banner_color, :string, default: "#5865F2"
    field :banner_url, :string
    field :banner_style, :string, default: "solid"
    field :profile_flag, :string, default: ""
    field :avatar_frame, :string, default: "none"
    field :bio, :string, default: ""
    field :pronouns, :string, default: ""
    field :status, :string, default: "ONLINE"
    field :status_emoji, :string, default: ""
    field :custom_status, :string
    field :allow_dms, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  def registration_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :password, :display_name, :handle, :avatar_color, :custom_status])
    |> validate_required([:email, :password, :display_name, :handle])
    |> update_change(:email, &String.downcase(String.trim(&1)))
    |> update_change(:handle, fn h ->
      h |> String.trim() |> String.trim_leading("@") |> String.downcase()
    end)
    |> validate_format(:email, ~r/^[^\s]+@[^\s]+\.[^\s]+$/)
    |> validate_length(:password, min: 8, max: 72)
    |> validate_length(:display_name, min: 1, max: 40)
    |> validate_length(:handle, min: 2, max: 32)
    |> validate_format(:handle, ~r/^[a-z0-9_.-]+$/)
    |> validate_format(:avatar_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> unique_constraint(:email)
    |> unique_constraint(:handle)
    |> hash_password()
  end

  def profile_changeset(user, attrs) do
    user
    |> cast(attrs, [
      :display_name,
      :avatar_color,
      :photo_url,
      :banner_color,
      :banner_url,
      :banner_style,
      :profile_flag,
      :avatar_frame,
      :bio,
      :pronouns,
      :status,
      :status_emoji,
      :custom_status,
      :allow_dms
    ])
    |> validate_length(:display_name, min: 1, max: 40)
    |> validate_length(:custom_status, max: 120)
    |> validate_length(:bio, max: 280)
    |> validate_length(:pronouns, max: 40)
    |> validate_length(:status_emoji, max: 16)
    |> validate_length(:profile_flag, max: 32)
    |> validate_format(:avatar_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> validate_format(:banner_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> validate_inclusion(:status, @valid_statuses)
    |> validate_inclusion(:avatar_frame, @valid_frames)
    |> validate_inclusion(:banner_style, @valid_banner_styles)
    |> sanitize_media_field(:photo_url)
    |> sanitize_media_field(:banner_url)
  end

  def password_changeset(user, attrs) do
    user
    |> cast(attrs, [:password])
    |> validate_required([:password])
    |> validate_length(:password, min: 8, max: 72)
    |> hash_password()
  end

  defp sanitize_media_field(changeset, field) do
    case Map.fetch(changeset.changes, field) do
      :error ->
        changeset

      {:ok, nil} ->
        changeset

      {:ok, raw} when is_binary(raw) ->
        trimmed = String.trim(raw)

        cond do
          trimmed == "" ->
            put_change(changeset, field, nil)

          String.starts_with?(trimmed, "https://") and String.length(trimmed) <= 1024 ->
            put_change(changeset, field, trimmed)

          true ->
            fname = trimmed |> String.split("?") |> List.first() |> Path.basename()

            if VoxGuild.Security.valid_media_filename?(fname) do
              put_change(changeset, field, fname)
            else
              add_error(changeset, field, "referência de mídia inválida")
            end
        end
    end
  end

  def public_json(%__MODULE__{} = u) do
    preferred = u.status || "ONLINE"
    live_status = VoxGuildWeb.Presence.effective_status(u.id, preferred)

    %{
      id: u.id,
      displayName: u.display_name,
      handle: u.handle,
      avatarColor: u.avatar_color || "#FFC400",
      photoUrl: VoxGuild.Security.sign_media_path(u.photo_url),
      bannerColor: u.banner_color || u.avatar_color || "#010813",
      bannerUrl: VoxGuild.Security.sign_media_path(u.banner_url),
      bannerStyle: u.banner_style || "solid",
      profileFlag: u.profile_flag || "",
      avatarFrame: u.avatar_frame || "none",
      bio: u.bio || "",
      pronouns: u.pronouns || "",
      status: live_status,
      preferredStatus: preferred,
      statusEmoji: u.status_emoji || "",
      customStatus: u.custom_status,
      allowDms: if(is_nil(u.allow_dms), do: true, else: u.allow_dms),
      createdAt: u.inserted_at
    }
  end

  def self_json(%__MODULE__{} = u) do
    preferred = u.status || "ONLINE"

    u
    |> public_json()
    |> Map.put(:status, preferred)
    |> Map.put(:preferredStatus, preferred)
    |> Map.put(:email, u.email)
  end

  defp hash_password(%Ecto.Changeset{valid?: true, changes: %{password: password}} = changeset) do
    changeset
    |> put_change(:password_hash, Pbkdf2.hash_pwd_salt(password))
    |> delete_change(:password)
  end

  defp hash_password(changeset), do: changeset
end
