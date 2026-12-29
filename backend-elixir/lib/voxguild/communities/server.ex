defmodule VoxGuild.Communities.Server do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "servers" do
    field :name, :string
    field :description, :string
    field :icon_initials, :string, default: "BR"
    field :accent_color, :string, default: "#FFC400"
    field :invite_code, :string
    field :icon_url, :string
    field :banner_url, :string

    belongs_to :owner, VoxGuild.Accounts.User
    has_many :roles, VoxGuild.Communities.ServerRole
    has_many :members, VoxGuild.Communities.ServerMember
    has_many :channels, VoxGuild.Communities.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(server, attrs) do
    server
    |> cast(attrs, [
      :name,
      :description,
      :icon_initials,
      :accent_color,
      :invite_code,
      :owner_id,
      :icon_url,
      :banner_url
    ])
    |> validate_required([:name, :icon_initials, :accent_color, :invite_code, :owner_id])
    |> validate_length(:name, min: 2, max: 50)
    |> validate_length(:description, max: 200)
    |> validate_length(:icon_initials, min: 1, max: 3)
    |> validate_format(:accent_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> update_change(:invite_code, &String.upcase(String.trim(&1)))
    |> validate_format(:invite_code, ~r/^[A-Z0-9]{5,12}$/)
    |> sanitize_media(:icon_url)
    |> sanitize_media(:banner_url)
    |> unique_constraint(:invite_code)
  end

  def update_changeset(server, attrs) do
    server
    |> cast(attrs, [
      :name,
      :description,
      :icon_initials,
      :accent_color,
      :icon_url,
      :banner_url
    ])
    |> validate_required([:name, :icon_initials, :accent_color])
    |> validate_length(:name, min: 2, max: 50)
    |> validate_length(:description, max: 200)
    |> validate_length(:icon_initials, min: 1, max: 3)
    |> validate_format(:accent_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> sanitize_media(:icon_url)
    |> sanitize_media(:banner_url)
  end

  defp sanitize_media(changeset, field) do
    case get_change(changeset, field) do
      nil ->
        changeset

      raw when is_binary(raw) ->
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
              add_error(changeset, field, "mídia inválida")
            end
        end
    end
  end

  def to_json(%__MODULE__{} = s, member_count \\ 0) do
    %{
      id: s.id,
      name: s.name,
      description: s.description,
      iconInitials: s.icon_initials,
      accentColor: s.accent_color,
      iconUrl: VoxGuild.Security.sign_media_path(s.icon_url),
      bannerUrl: VoxGuild.Security.sign_media_path(s.banner_url),
      ownerId: s.owner_id,
      inviteCode: s.invite_code,
      memberCount: member_count,
      createdAt: s.inserted_at
    }
  end
end
