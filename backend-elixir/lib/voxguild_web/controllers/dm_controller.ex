defmodule VoxGuildWeb.DmController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Messaging

  def index(conn, _params) do
    threads = Messaging.list_dm_threads(conn.assigns.current_user)
    json(conn, %{threads: threads})
  end

  def open(conn, params) do
    peer_id = params["peerId"] || params["peer_id"]

    with {:ok, thread} <- Messaging.open_or_create_dm_thread(conn.assigns.current_user, peer_id) do
      json(conn, %{thread: thread})
    end
  end

  def messages(conn, %{"thread_id" => thread_id}) do
    with {:ok, messages} <- Messaging.list_dm_messages(conn.assigns.current_user, thread_id) do
      json(conn, %{messages: messages})
    end
  end

  def pins(conn, %{"thread_id" => thread_id}) do
    with {:ok, messages} <- Messaging.list_dm_pinned_messages(conn.assigns.current_user, thread_id) do
      json(conn, %{messages: messages})
    end
  end

  def create_message(conn, %{"thread_id" => thread_id} = params) do
    with {:ok, message} <- Messaging.create_dm_message(conn.assigns.current_user, thread_id, params) do
      conn |> put_status(:created) |> json(%{message: message})
    end
  end

  def update_message(conn, %{"thread_id" => thread_id, "message_id" => message_id} = params) do
    with {:ok, message} <-
           Messaging.update_dm_message(
             conn.assigns.current_user,
             thread_id,
             message_id,
             params["content"]
           ) do
      json(conn, %{message: message})
    end
  end

  def delete_message(conn, %{"thread_id" => thread_id, "message_id" => message_id}) do
    with :ok <- Messaging.delete_dm_message(conn.assigns.current_user, thread_id, message_id) do
      json(conn, %{ok: true})
    end
  end

  def toggle_pin(conn, %{"thread_id" => thread_id, "message_id" => message_id}) do
    with {:ok, message} <-
           Messaging.toggle_dm_pin(conn.assigns.current_user, thread_id, message_id) do
      json(conn, %{message: message})
    end
  end

  def vote(conn, %{"thread_id" => thread_id, "message_id" => message_id} = params) do
    option_id = params["optionId"] || params["option_id"] || "0"

    with {:ok, message} <-
           Messaging.vote_dm_poll(conn.assigns.current_user, thread_id, message_id, option_id) do
      json(conn, %{message: message})
    end
  end

  def toggle_reaction(conn, %{"thread_id" => thread_id, "message_id" => message_id, "emoji" => emoji}) do
    with {:ok, message} <-
           Messaging.toggle_dm_reaction(conn.assigns.current_user, thread_id, message_id, emoji) do
      json(conn, %{message: message})
    end
  end
end
