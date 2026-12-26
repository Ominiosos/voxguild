defmodule VoxGuild.Repo.Migrations.CreateUploadedMediaAndFriendships do
  use Ecto.Migration

  def change do
    create table(:uploaded_media, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :filename, :string, null: false
      add :content_type, :string, null: false
      add :data, :binary, null: false
      add :uploader_id, references(:users, type: :binary_id, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:uploaded_media, [:filename])

    create table(:friendships, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :requester_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :addressee_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :status, :string, null: false, default: "PENDING"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:friendships, [:requester_id, :addressee_id])
    create index(:friendships, [:addressee_id])
  end
end
