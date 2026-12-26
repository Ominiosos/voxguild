defmodule VoxGuild.Communities.ServerRole do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "server_roles" do
    field :name, :string
    field :color_hex, :string, default: "#949BA4"
    field :priority, :integer, default: 10
    field :can_manage_channels, :boolean, default: false
    field :can_manage_roles, :boolean, default: false
    field :can_moderate_messages, :boolean, default: false
    field :can_kick_members, :boolean, default: false
    field :default_role, :boolean, default: false

    belongs_to :server, VoxGuild.Communities.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(role, attrs) do
    role
    |> cast(attrs, [
      :server_id,
      :name,
      :color_hex,
      :priority,
      :can_manage_channels,
      :can_manage_roles,
      :can_moderate_messages,
      :can_kick_members,
      :default_role
    ])
    |> validate_required([:server_id, :name, :color_hex])
    |> validate_length(:name, min: 1, max: 32)
    |> validate_format(:color_hex, ~r/^#[0-9A-Fa-f]{6}$/)
  end

  def to_json(%__MODULE__{} = r) do
    %{
      id: r.id,
      serverId: r.server_id,
      name: r.name,
      colorHex: r.color_hex,
      priority: r.priority,
      canManageChannels: r.can_manage_channels,
      canManageRoles: r.can_manage_roles,
      canModerateMessages: r.can_moderate_messages,
      canKickMembers: r.can_kick_members,
      defaultRole: r.default_role
    }
  end
end
