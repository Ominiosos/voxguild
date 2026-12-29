defmodule VoxGuild.Repo.Migrations.AddBadrollsFullDiscordFeatures do
  use Ecto.Migration

  def change do
    alter table(:servers) do
      add :icon_url, :string
      add :banner_url, :string
    end

    alter table(:channels) do
      add :category, :string
      add :slowmode_seconds, :integer, default: 0, null: false
    end

    alter table(:messages) do
      add :pinned, :boolean, default: false, null: false
      add :pinned_at, :utc_datetime
      add :parent_message_id, references(:messages, type: :binary_id, on_delete: :delete_all)
      add :thread_title, :string
      add :attachment_url, :string
      add :attachment_name, :string
      add :poll_data, :map
      add :roll_data, :map
    end

    create index(:messages, [:channel_id, :pinned])
    create index(:messages, [:parent_message_id])

    alter table(:dm_messages) do
      add :pinned, :boolean, default: false, null: false
      add :pinned_at, :utc_datetime
      add :attachment_url, :string
      add :attachment_name, :string
      add :poll_data, :map
      add :roll_data, :map
    end

    create index(:dm_messages, [:thread_id, :pinned])
  end
end
