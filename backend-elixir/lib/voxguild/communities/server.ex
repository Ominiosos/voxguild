defmodule VoxGuild.Communities.Server do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "servers" do
    field :name, :string
    field :description, :string
    field :icon_initials, :string, default: "VG"
    field :accent_color, :string, default: "#5865F2"
    field :invite_code, :string

    belongs_to :owner, VoxGuild.Accounts.User
    has_many :roles, VoxGuild.Communities.ServerRole
    has_many :members, VoxGuild.Communities.ServerMember
    has_many :channels, VoxGuild.Communities.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(server, attrs) do
    server
    |> cast(attrs, [:name, :description, :icon_initials, :accent_color, :invite_code, :owner_id])
    |> validate_required([:name, :icon_initials, :accent_color, :invite_code, :owner_id])
    |> validate_length(:name, min: 2, max: 50)
    |> validate_length(:description, max: 200)
    |> validate_length(:icon_initials, min: 1, max: 3)
    |> validate_format(:accent_color, ~r/^#[0-9A-Fa-f]{6}$/)
    |> update_change(:invite_code, &String.upcase(String.trim(&1)))
    |> validate_format(:invite_code, ~r/^[A-Z0-9]{5,12}$/)
    |> unique_constraint(:invite_code)
  end

  def to_json(%__MODULE__{} = s, member_count \\ 0) do
    %{
      id: s.id,
      name: s.name,
      description: s.description,
      iconInitials: s.icon_initials,
      accentColor: s.accent_color,
      ownerId: s.owner_id,
      inviteCode: s.invite_code,
      memberCount: member_count,
      createdAt: s.inserted_at
    }
  end
end
