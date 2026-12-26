defmodule VoxGuildWeb.ChatChannel do
  use VoxGuildWeb, :channel
  alias VoxGuild.{Communities, Messaging}

  @impl true
  def join("channel:" <> channel_id, _payload, socket) do
    user = socket.assigns.current_user

    with %{} = channel <- Communities.get_channel(channel_id),
         true <- Communities.member?(channel.server_id, user.id) do
      {:ok, assign(socket, :channel_id, channel_id)}
    else
      _ -> {:error, %{reason: "forbidden"}}
    end
  end

  @impl true
  def handle_in("send_message", payload, socket) do
    user = socket.assigns.current_user
    channel_id = socket.assigns.channel_id

    case Messaging.create_message(user, channel_id, payload) do
      {:ok, msg} -> {:reply, {:ok, msg}, socket}
      {:error, _} -> {:reply, {:error, %{reason: "could_not_send"}}, socket}
    end
  end

  @impl true
  def handle_in("toggle_reaction", %{"messageId" => msg_id, "emoji" => emoji}, socket) do
    user = socket.assigns.current_user
    channel_id = socket.assigns.channel_id

    case Messaging.toggle_reaction(user, channel_id, msg_id, emoji) do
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
