defmodule VoxGuildWeb.Plugs.SecurityHeadersPlug do
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    conn
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("x-frame-options", "DENY")
    |> put_resp_header("referrer-policy", "no-referrer")
    |> put_resp_header("permissions-policy", "geolocation=(), payment=(), usb=()")
    |> put_resp_header("cross-origin-opener-policy", "same-origin")
    |> maybe_no_store()
  end

  defp maybe_no_store(%Plug.Conn{request_path: "/api/media/" <> _} = conn), do: conn

  defp maybe_no_store(%Plug.Conn{request_path: "/api/" <> _} = conn) do
    put_resp_header(conn, "cache-control", "no-store, private, max-age=0")
  end

  defp maybe_no_store(conn), do: conn
end
