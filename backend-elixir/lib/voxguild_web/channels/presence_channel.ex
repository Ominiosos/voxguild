defmodule VoxGuildWeb.PresenceChannel do
  use VoxGuildWeb, :channel
  alias VoxGuildWeb.Presence

  @impl true
  def join("presence:lobby", _payload, socket) do
    send(self(), :after_join)
    {:ok, socket}
  end

  @impl true
  def handle_info(:after_join, socket) do
    user = socket.assigns.current_user

    {:ok, _} =
      Presence.track(socket, user.id, %{
        displayName: user.display_name,
        handle: user.handle,
        avatarColor: user.avatar_color,
        status: user.status,
        customStatus: user.custom_status,
        onlineAt: System.system_time(:second)
      })

    push(socket, "presence_state", Presence.list(socket))
    {:noreply, socket}
  end

  @impl true
  def handle_info({:user_updated, user_json}, socket) do
    push(socket, "user_updated", user_json)

    if user_json.id == socket.assigns.current_user.id do
      Presence.update(socket, user_json.id, fn meta ->
        meta
        |> Map.put(:displayName, user_json.displayName)
        |> Map.put(:avatarColor, user_json.avatarColor)
        |> Map.put(:status, user_json.status)
        |> Map.put(:customStatus, user_json.customStatus)
      end)
    end

    {:noreply, socket}
  end

  @impl true
  def handle_in("update_status", %{"status" => status} = payload, socket) do
    user = socket.assigns.current_user
    attrs = %{"status" => status}
    attrs = if Map.has_key?(payload, "customStatus"), do: Map.put(attrs, "custom_status", payload["customStatus"]), else: attrs

    case VoxGuild.Accounts.update_profile(user, attrs) do
      {:ok, updated} -> {:reply, {:ok, VoxGuild.Accounts.User.self_json(updated)}, assign(socket, :current_user, updated)}
      {:error, _} -> {:reply, {:error, %{reason: "invalid_status"}}, socket}
    end
  end
end
