defmodule VoxGuild.Repo.Migrations.CreateVoxGuildSchema do
  use Ecto.Migration

  def change do
    create table(:users, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :email, :string, null: false
      add :password_hash, :string, null: false
      add :display_name, :string, null: false
      add :handle, :string, null: false
      add :avatar_color, :string, null: false, default: "#5865F2"
      add :photo_url, :string
      add :status, :string, null: false, default: "ONLINE"
      add :custom_status, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:users, [:email])
    create unique_index(:users, [:handle])

    create table(:servers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :description, :string
      add :icon_initials, :string, null: false, default: "VG"
      add :accent_color, :string, null: false, default: "#5865F2"
      add :owner_id, references(:users, type: :binary_id, on_delete: :restrict), null: false
      add :invite_code, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:servers, [:invite_code])
    create index(:servers, [:owner_id])

    create table(:server_roles, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :server_id, references(:servers, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :color_hex, :string, null: false, default: "#949BA4"
      add :priority, :integer, null: false, default: 10
      add :can_manage_channels, :boolean, null: false, default: false
      add :can_manage_roles, :boolean, null: false, default: false
      add :can_moderate_messages, :boolean, null: false, default: false
      add :can_kick_members, :boolean, null: false, default: false
      add :default_role, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create index(:server_roles, [:server_id])

    create table(:server_members, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :server_id, references(:servers, type: :binary_id, on_delete: :delete_all), null: false
      add :user_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :role_id, references(:server_roles, type: :binary_id, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create unique_index(:server_members, [:server_id, :user_id])
    create index(:server_members, [:user_id])

    create table(:channels, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :server_id, references(:servers, type: :binary_id, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :type, :string, null: false, default: "TEXT"
      add :topic, :string
      add :position, :integer, null: false, default: 0
      add :created_by, references(:users, type: :binary_id, on_delete: :nilify_all)

      timestamps(type: :utc_datetime)
    end

    create index(:channels, [:server_id, :position])

    create table(:messages, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :channel_id, references(:channels, type: :binary_id, on_delete: :delete_all), null: false
      add :author_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :content, :text, null: false, default: ""
      add :image_url, :string
      add :reply_to_message_id, references(:messages, type: :binary_id, on_delete: :nilify_all)
      add :reply_to_author_name, :string
      add :reply_to_preview, :string
      add :reactions, :map, null: false, default: %{}
      add :edited, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create index(:messages, [:channel_id, :inserted_at])

    create table(:dm_threads, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_a_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :user_b_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :last_message_preview, :string, null: false, default: ""
      add :last_message_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:dm_threads, [:user_a_id, :user_b_id])
    create index(:dm_threads, [:user_b_id])

    create table(:dm_messages, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :thread_id, references(:dm_threads, type: :binary_id, on_delete: :delete_all), null: false
      add :author_id, references(:users, type: :binary_id, on_delete: :delete_all), null: false
      add :content, :text, null: false, default: ""
      add :image_url, :string
      add :reply_to_message_id, references(:dm_messages, type: :binary_id, on_delete: :nilify_all)
      add :reply_to_author_name, :string
      add :reply_to_preview, :string
      add :reactions, :map, null: false, default: %{}
      add :edited, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create index(:dm_messages, [:thread_id, :inserted_at])
  end
end
