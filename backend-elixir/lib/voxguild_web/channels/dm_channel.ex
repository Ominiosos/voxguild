defmodule VoxGuildWeb.DmChannel do
  use VoxGuildWeb, :channel
  alias VoxGuild.Messaging

  @impl true
  def join("dm:" <> thread_id, _payload, socket) do
    user = socket.assigns.current_user

    case Messaging.get_dm_thread_for_user(thread_id, user.id) do
      {:ok, _thread} -> {:ok, assign(socket, :thread_id, thread_id)}
      _ -> {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_in("send_message", payload, socket) do
    user = socket.assigns.current_user
    thread_id = socket.assigns.thread_id

    case Messaging.create_dm_message(user, thread_id, payload) do
      {:ok, msg} -> {:reply, {:ok, msg}, socket}
      {:error, _} -> {:reply, {:error, %{reason: "could_not_send"}}, socket}
    end
  end

  @impl true
  def handle_in("toggle_reaction", %{"messageId" => msg_id, "emoji" => emoji}, socket) do
    user = socket.assigns.current_user
    thread_id = socket.assigns.thread_id

    case Messaging.toggle_dm_reaction(user, thread_id, msg_id, emoji) do
      {:ok, msg} -> {:reply, {:ok, msg}, socket}
      {:error, _} -> {:reply, {:error, %{reason: "reaction_failed"}}, socket}
    end
  end

  @impl true
  def handle_in("typing", _payload, socket) do
    user = socket.assigns.current_user

    broadcast_from!(socket, "user_typing", %{
      userId: user.id,
      displayName: user.display_name
    })

    {:noreply, socket}
  end
end
