defmodule VoxGuild.Friends.Friendship do
  use Ecto.Schema
  import Ecto.Changeset
  alias VoxGuild.Accounts.User

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_statuses ~w(PENDING ACCEPTED BLOCKED)

  schema "friendships" do
    field :status, :string, default: "PENDING"
    belongs_to :requester, User
    belongs_to :addressee, User

    timestamps(type: :utc_datetime)
  end

  def changeset(friendship, attrs) do
    friendship
    |> cast(attrs, [:requester_id, :addressee_id, :status])
    |> validate_required([:requester_id, :addressee_id, :status])
    |> validate_inclusion(:status, @valid_statuses)
    |> unique_constraint([:requester_id, :addressee_id])
  end
end
