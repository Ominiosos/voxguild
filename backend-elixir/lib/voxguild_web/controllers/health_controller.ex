defmodule VoxGuildWeb.HealthController do
  use VoxGuildWeb, :controller

  def index(conn, _params) do
    json(conn, %{
      status: "ok",
      service: "voxguild-elixir",
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601()
    })
  end
end
