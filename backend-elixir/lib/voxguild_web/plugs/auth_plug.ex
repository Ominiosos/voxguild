defmodule VoxGuildWeb.Plugs.AuthPlug do
  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias VoxGuild.{Accounts, Token}

  def init(opts), do: opts

  def call(conn, _opts) do
    with ["Bearer " <> token] <- get_req_header(conn, "authorization"),
         {:ok, %{"sub" => user_id} = claims} <- Token.verify_auth_token(token),
         %{} = user <- Accounts.get_user_cached(user_id) do
      conn
      |> assign(:current_user, user)
      |> assign(:auth_claims, claims)
    else
      _ ->
        conn
        |> put_status(:unauthorized)
        |> json(%{error: "unauthorized"})
        |> halt()
    end
  end
end
