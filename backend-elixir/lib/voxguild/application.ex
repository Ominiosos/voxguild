defmodule VoxGuild.Application do
  @moduledoc false
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      VoxGuild.Security,
      VoxGuild.Repo,
      {Phoenix.PubSub, name: VoxGuild.PubSub},
      VoxGuildWeb.Presence,
      VoxGuildWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: VoxGuild.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    VoxGuildWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
