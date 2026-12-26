defmodule VoxGuild.Repo.Migrations.AddServerProfilesFlagsAndCustomMedia do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :profile_flag, :string, default: ""
      add :banner_style, :string, default: "solid"
    end

    alter table(:server_members) do
      add :nickname, :string
      add :server_avatar_url, :string
      add :server_banner_url, :string
    end

    create table(:custom_emojis, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :image_url, :string, null: false
      add :is_animated, :boolean, default: false
      add :kind, :string, default: "EMOJI"
      add :creator_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :server_id, references(:servers, type: :binary_id, on_delete: :delete_all)

      timestamps(type: :utc_datetime)
    end

    create index(:custom_emojis, [:creator_id])
    create index(:custom_emojis, [:server_id])
  end
end
