defmodule VoxGuildWeb.VoiceController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Voice

  def issue_token(conn, %{"channel_id" => channel_id}) do
    req_host = extract_host(conn)

    with {:ok, session} <- Voice.issue_voice_session(conn.assigns.current_user, channel_id, req_host) do
      json(conn, session)
    end
  end

  def issue_dm_token(conn, %{"thread_id" => thread_id}) do
    req_host = extract_host(conn)

    with {:ok, session} <- Voice.issue_dm_voice_session(conn.assigns.current_user, thread_id, req_host) do
      json(conn, session)
    end
  end

  def issue_nettest_token(conn, _params) do
    req_host = extract_host(conn)
    {:ok, session} = Voice.issue_nettest_session(conn.assigns.current_user, req_host)
    json(conn, session)
  end

  def sfu_event(conn, params) do
    with :ok <- Voice.handle_sfu_event(params) do
      json(conn, %{ok: true})
    end
  end

  defp extract_host(conn) do
    case get_req_header(conn, "host") |> List.first() do
      nil -> conn.host
      host_port -> host_port |> String.split(":") |> List.first()
    end
  end
end
