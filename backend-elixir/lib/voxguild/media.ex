defmodule VoxGuild.Media do
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Communities
  alias VoxGuild.Communities.ServerMember
  alias VoxGuild.Media.CustomAsset
  alias VoxGuild.Repo

  def list_available_assets(%User{id: user_id}) do
    member_server_ids =
      Repo.all(from m in ServerMember, where: m.user_id == ^user_id, select: m.server_id)

    CustomAsset
    |> where([a], a.creator_id == ^user_id or a.server_id in ^member_server_ids)
    |> order_by([a], desc: a.inserted_at)
    |> limit(200)
    |> Repo.all()
    |> Enum.map(&CustomAsset.to_json/1)
  end

  def create_asset(%User{} = user, attrs) do
    server_id =
      case attrs["server_id"] || attrs["serverId"] do
        s when is_binary(s) and s != "" -> s
        _ -> nil
      end

    if server_id != nil and not Communities.member?(server_id, user.id) do
      {:error, :forbidden}
    else
      kind =
        case String.upcase(to_string(attrs["kind"] || "EMOJI")) do
          "GIF" -> "GIF"
          _ -> "EMOJI"
        end

      changeset =
        %CustomAsset{}
        |> CustomAsset.changeset(%{
          name: attrs["name"] || "custom",
          image_url: attrs["image_url"] || attrs["imageUrl"] || attrs["filename"],
          kind: kind,
          creator_id: user.id,
          server_id: server_id
        })

      with {:ok, asset} <- Repo.insert(changeset) do
        payload = CustomAsset.to_json(asset)

        if server_id != nil and Process.whereis(VoxGuild.PubSub) do
          VoxGuildWeb.Endpoint.broadcast("server:#{server_id}", "custom_emoji_created", payload)
        end

        {:ok, payload}
      end
    end
  end

  def delete_asset(%User{} = user, asset_id) do
    case Repo.get(CustomAsset, asset_id) do
      nil ->
        {:error, :not_found}

      %CustomAsset{} = asset ->
        can_delete =
          asset.creator_id == user.id or
            (asset.server_id != nil and
               case Communities.get_server(asset.server_id) do
                 nil -> false
                 srv -> Communities.has_permission?(srv, user.id, :can_manage_channels)
               end)

        if can_delete do
          {:ok, _} = Repo.delete(asset)

          if asset.server_id != nil and Process.whereis(VoxGuild.PubSub) do
            VoxGuildWeb.Endpoint.broadcast("server:#{asset.server_id}", "custom_emoji_deleted", %{
              id: asset.id,
              serverId: asset.server_id
            })
          end

          :ok
        else
          {:error, :forbidden}
        end
    end
  end

  @doc """
  Signs custom emoji filenames embedded in message reactions ("ce:<id>:<name>:<filename>")
  so clients always receive fresh valid `/api/media/...` signed URLs while DB stores canonical keys.
  """
  def sign_reactions_for_json(reactions) when is_map(reactions) do
    Map.new(reactions, fn {key, users} ->
      case parse_custom_reaction_key(key) do
        {:ok, id, name, fname} ->
          signed = VoxGuild.Security.sign_media_path(fname) || fname
          {"ce:#{id}:#{name}:#{signed}", users}

        :standard ->
          {key, users}
      end
    end)
  end

  def sign_reactions_for_json(_), do: %{}

  @doc """
  Normalizes an incoming reaction emoji string so `"ce:<id>:<name>:<signed_url>"`
  collapses back to canonical `"ce:<id>:<name>:<filename>"` in the database.
  """
  def canonicalize_reaction_key(raw) when is_binary(raw) do
    trimmed = String.trim(raw)

    case parse_custom_reaction_key(trimmed) do
      {:ok, id, name, fname} ->
        if VoxGuild.Security.valid_media_filename?(fname) do
          "ce:#{id}:#{name}:#{fname}"
        else
          ""
        end

      :standard ->
        String.slice(trimmed, 0, 32)
    end
  end

  def canonicalize_reaction_key(_), do: ""

  defp parse_custom_reaction_key("ce:" <> rest) do
    case String.split(rest, ":", parts: 3) do
      [id, name, ref] when id != "" and name != "" and ref != "" ->
        fname = ref |> String.split("?") |> List.first() |> Path.basename()
        {:ok, id, name, fname}

      _ ->
        :standard
    end
  end

  defp parse_custom_reaction_key(_), do: :standard
end
