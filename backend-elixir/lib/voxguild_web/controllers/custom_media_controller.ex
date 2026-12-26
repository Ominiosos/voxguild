defmodule VoxGuildWeb.CustomMediaController do
  use VoxGuildWeb, :controller
  alias VoxGuild.Media

  def index(conn, _params) do
    assets = Media.list_available_assets(conn.assigns.current_user)
    json(conn, %{assets: assets})
  end

  def create(conn, params) do
    with {:ok, asset} <- Media.create_asset(conn.assigns.current_user, params) do
      conn
      |> put_status(:created)
      |> json(%{asset: asset})
    end
  end

  def delete(conn, %{"id" => id}) do
    with :ok <- Media.delete_asset(conn.assigns.current_user, id) do
      json(conn, %{ok: true})
    end
  end
end
