defmodule VoxGuildWeb.Plugs.InternalAuthPlug do
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts), do: opts

  def call(conn, _opts) do
    expected = Application.fetch_env!(:voxguild, :internal_shared_secret)

    case get_req_header(conn, "x-vox-internal-secret") do
      [provided] when byte_size(provided) == byte_size(expected) ->
        if :crypto.hash_equals(provided, expected) do
          conn
        else
          unauthorized(conn)
        end

      _ ->
        unauthorized(conn)
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "invalid_internal_secret"})
    |> halt()
  end
end
