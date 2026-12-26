defmodule VoxGuild.Repo do
  @adapter (if Mix.env() != :prod and System.get_env("VOX_DB_ADAPTER") == "sqlite" do
              Ecto.Adapters.SQLite3
            else
              Ecto.Adapters.Postgres
            end)

  use Ecto.Repo,
    otp_app: :voxguild,
    adapter: @adapter
end
