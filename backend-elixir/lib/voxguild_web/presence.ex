defmodule VoxGuildWeb.Presence do
  use Phoenix.Presence,
    otp_app: :voxguild,
    pubsub_server: VoxGuild.PubSub
end
