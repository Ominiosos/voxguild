defmodule VoxGuildWeb.Presence do
  use Phoenix.Presence,
    otp_app: :voxguild,
    pubsub_server: VoxGuild.PubSub

  @lobby_topic "presence:lobby"

  @doc """
  Returns true when `user_id` currently holds at least one active WebSocket
  connection tracked in `presence:lobby`.
  """
  def user_connected?(user_id) when is_binary(user_id) and user_id != "" do
    if Process.whereis(__MODULE__) do
      case get_by_key(@lobby_topic, user_id) do
        [] -> false
        _ -> true
      end
    else
      false
    end
  rescue
    _ -> false
  end

  def user_connected?(_), do: false

  @doc """
  Computes the real-time visible presence status for other users:
  - If the user has no active WebSocket in `presence:lobby`, always `"OFFLINE"`.
  - If connected and their chosen status is `"OFFLINE"` (Invisible), still `"OFFLINE"` to others.
  - Otherwise returns their live chosen status (`"ONLINE"`, `"IDLE"`, `"DND"`).
  """
  def effective_status(user_id, stored_status) do
    if user_connected?(user_id) do
      case stored_status do
        s when s in ["ONLINE", "IDLE", "DND", "OFFLINE"] -> s
        _ -> "ONLINE"
      end
    else
      "OFFLINE"
    end
  end
end
