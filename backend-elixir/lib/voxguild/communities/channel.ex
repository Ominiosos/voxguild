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
    field :category, :string
    field :slowmode_seconds, :integer, default: 0
    field :position, :integer, default: 0

    belongs_to :server, VoxGuild.Communities.Server
    belongs_to :creator, VoxGuild.Accounts.User, foreign_key: :created_by

    timestamps(type: :utc_datetime)
  end

  def changeset(channel, attrs) do
    channel
    |> cast(attrs, [
      :server_id,
      :name,
      :type,
      :topic,
      :category,
      :slowmode_seconds,
      :position,
      :created_by
    ])
    |> validate_required([:server_id, :name, :type])
    |> update_change(:type, &String.upcase(String.trim(&1)))
    |> validate_inclusion(:type, @valid_types)
    |> validate_length(:name, min: 1, max: 40)
    |> validate_length(:topic, max: 160)
    |> validate_length(:category, max: 40)
    |> validate_number(:slowmode_seconds, greater_than_or_equal_to: 0, less_than_or_equal_to: 3600)
  end

  def update_changeset(channel, attrs) do
    channel
    |> cast(attrs, [:name, :topic, :category, :slowmode_seconds, :position])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 40)
    |> validate_length(:topic, max: 160)
    |> validate_length(:category, max: 40)
    |> validate_number(:slowmode_seconds, greater_than_or_equal_to: 0, less_than_or_equal_to: 3600)
  end

  def to_json(%__MODULE__{} = c) do
    default_cat = if c.type == "VOICE", do: "RITUAIS DE VOZ", else: "CÂMARAS DE TEXTO"
    cat = if is_binary(c.category) and String.trim(c.category) != "", do: String.trim(c.category), else: default_cat

    %{
      id: c.id,
      serverId: c.server_id,
      name: c.name,
      type: c.type,
      topic: c.topic,
      category: cat,
      slowmodeSeconds: c.slowmode_seconds || 0,
      position: c.position,
      createdBy: c.created_by,
      createdAt: c.inserted_at
    }
  end
end
