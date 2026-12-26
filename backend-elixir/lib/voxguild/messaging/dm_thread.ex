defmodule VoxGuild.Messaging.DmThread do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "dm_threads" do
    field :last_message_preview, :string, default: ""
    field :last_message_at, :utc_datetime

    belongs_to :user_a, VoxGuild.Accounts.User
    belongs_to :user_b, VoxGuild.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(thread, attrs) do
    thread
    |> cast(attrs, [:user_a_id, :user_b_id, :last_message_preview, :last_message_at])
    |> validate_required([:user_a_id, :user_b_id])
    |> unique_constraint([:user_a_id, :user_b_id])
  end

  def to_json(%__MODULE__{user_a: a, user_b: b} = t, my_user_id) do
    peer = if a.id == my_user_id, do: b, else: a

    %{
      id: t.id,
      peer: VoxGuild.Accounts.User.public_json(peer),
      lastMessagePreview: t.last_message_preview,
      lastMessageAt: t.last_message_at || t.updated_at
    }
  end
end
