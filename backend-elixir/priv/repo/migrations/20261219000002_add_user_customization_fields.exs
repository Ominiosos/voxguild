defmodule VoxGuild.Repo.Migrations.AddUserCustomizationFields do
  use Ecto.Migration

  def change do
    alter table(:users) do
      add :bio, :string, default: ""
      add :pronouns, :string, default: ""
      add :banner_color, :string, default: "#5865F2"
      add :banner_url, :string
      add :avatar_frame, :string, default: "none"
      add :status_emoji, :string, default: ""
      add :allow_dms, :boolean, default: true
    end
  end
end
