defmodule VoxGuildWeb.Plugs.RateLimitPlug do
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts) do
    %{
      scope: Keyword.get(opts, :scope, :general),
      max: Keyword.get(opts, :max, 60),
      window: Keyword.get(opts, :window, 60)
    }
  end

  def call(conn, %{scope: scope, max: max_req, window: window}) do
    actor =
      case conn.assigns[:current_user] do
        %{id: uid} when is_binary(uid) -> "u:#{uid}"
        _ -> "ip:#{client_ip(conn)}"
      end

    key = "#{scope}:#{actor}"

    case VoxGuild.Security.check_rate_limit(key, max_req, window) do
      :ok ->
        conn

      {:error, :rate_limited, retry_after} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(retry_after))
        |> put_status(:too_many_requests)
        |> json(%{
          error: "Muitas solicitações seguidas. Aguarde #{retry_after}s e tente novamente."
        })
        |> halt()
    end
  end

  defp client_ip(conn) do
    conn.remote_ip |> :inet.ntoa() |> to_string()
  end
end
