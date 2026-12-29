defmodule VoxGuildWeb.MessageController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Messaging

  def index(conn, %{"channel_id" => channel_id}) do
    with {:ok, messages} <- Messaging.list_messages(conn.assigns.current_user, channel_id) do
      json(conn, %{messages: messages})
    end
  end

  def thread(conn, %{"channel_id" => channel_id, "message_id" => message_id}) do
    with {:ok, payload} <-
           Messaging.list_thread_messages(conn.assigns.current_user, channel_id, message_id) do
      json(conn, payload)
    end
  end

  def pins(conn, %{"channel_id" => channel_id}) do
    with {:ok, messages} <- Messaging.list_pinned_messages(conn.assigns.current_user, channel_id) do
      json(conn, %{messages: messages})
    end
  end

  def search(conn, %{"server_id" => server_id} = params) do
    with {:ok, messages} <-
           Messaging.search_server_messages(
             conn.assigns.current_user,
             server_id,
             params["q"] || ""
           ) do
      json(conn, %{messages: messages})
    end
  end

  def create(conn, %{"channel_id" => channel_id} = params) do
    with {:ok, message} <- Messaging.create_message(conn.assigns.current_user, channel_id, params) do
      conn |> put_status(:created) |> json(%{message: message})
    end
  end

  def update(conn, %{"channel_id" => channel_id, "message_id" => message_id} = params) do
    with {:ok, message} <-
           Messaging.update_message(
             conn.assigns.current_user,
             channel_id,
             message_id,
             params["content"]
           ) do
      json(conn, %{message: message})
    end
  end

  def toggle_pin(conn, %{"channel_id" => channel_id, "message_id" => message_id}) do
    with {:ok, message} <- Messaging.toggle_pin(conn.assigns.current_user, channel_id, message_id) do
      json(conn, %{message: message})
    end
  end

  def vote(conn, %{"channel_id" => channel_id, "message_id" => message_id} = params) do
    option_id = params["optionId"] || params["option_id"] || "0"

    with {:ok, message} <-
           Messaging.vote_poll(conn.assigns.current_user, channel_id, message_id, option_id) do
      json(conn, %{message: message})
    end
  end

  def toggle_reaction(conn, %{
        "channel_id" => channel_id,
        "message_id" => message_id,
        "emoji" => emoji
      }) do
    with {:ok, message} <-
           Messaging.toggle_reaction(conn.assigns.current_user, channel_id, message_id, emoji) do
      json(conn, %{message: message})
    end
  end

  def delete(conn, %{"channel_id" => channel_id, "message_id" => message_id}) do
    with :ok <- Messaging.delete_message(conn.assigns.current_user, channel_id, message_id) do
      json(conn, %{ok: true})
    end
  end
end
