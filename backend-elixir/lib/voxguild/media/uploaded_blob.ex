defmodule VoxGuild.Media.UploadedBlob do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "uploaded_media" do
    field :filename, :string
    field :content_type, :string
    field :data, :binary
    field :uploader_id, :binary_id

    timestamps(type: :utc_datetime)
  end

  def changeset(blob, attrs) do
    blob
    |> cast(attrs, [:filename, :content_type, :data, :uploader_id])
    |> validate_required([:filename, :content_type, :data])
    |> unique_constraint(:filename)
  end
end
