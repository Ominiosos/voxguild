defmodule VoxGuild.Communities.Channel do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_types ~w(TEXT VOICE)

  schema "channels" do
    field :name, :string
    field :type, :string, default: "TEXT"
    field :topic, :string
    field :position, :integer, default: 0

    belongs_to :server, VoxGuild.Communities.Server
    belongs_to :creator, VoxGuild.Accounts.User, foreign_key: :created_by

    timestamps(type: :utc_datetime)
  end

  def changeset(channel, attrs) do
    channel
    |> cast(attrs, [:server_id, :name, :type, :topic, :position, :created_by])
    |> validate_required([:server_id, :name, :type])
    |> update_change(:type, &String.upcase(String.trim(&1)))
    |> validate_inclusion(:type, @valid_types)
    |> validate_length(:name, min: 1, max: 40)
    |> validate_length(:topic, max: 160)
  end

  def to_json(%__MODULE__{} = c) do
    %{
      id: c.id,
      serverId: c.server_id,
      name: c.name,
      type: c.type,
      topic: c.topic,
      position: c.position,
      createdBy: c.created_by,
      createdAt: c.inserted_at
    }
  end
end
