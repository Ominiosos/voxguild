defmodule VoxGuild.Media.CustomAsset do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @valid_kinds ~w(EMOJI GIF)

  schema "custom_emojis" do
    field :name, :string
    field :image_url, :string
    field :is_animated, :boolean, default: false
    field :kind, :string, default: "EMOJI"

    belongs_to :creator, VoxGuild.Accounts.User
    belongs_to :server, VoxGuild.Communities.Server

    timestamps(type: :utc_datetime)
  end

  def changeset(asset, attrs) do
    asset
    |> cast(attrs, [:name, :image_url, :is_animated, :kind, :creator_id, :server_id])
    |> validate_required([:name, :image_url, :creator_id])
    |> update_change(:name, &normalize_name/1)
    |> validate_length(:name, min: 2, max: 32)
    |> validate_format(:name, ~r/^[a-z0-9_-]+$/)
    |> validate_inclusion(:kind, @valid_kinds)
    |> sanitize_and_detect_animation()
  end

  defp normalize_name(raw) when is_binary(raw) do
    cleaned =
      raw
      |> String.trim()
      |> String.trim(":")
      |> String.downcase()
      |> String.replace(~r/\s+/, "_")
      |> String.replace(~r/[^a-z0-9_-]/, "")

    if cleaned == "", do: "emoji", else: String.slice(cleaned, 0, 32)
  end

  defp normalize_name(other), do: other

  defp sanitize_and_detect_animation(changeset) do
    case get_change(changeset, :image_url) do
      nil ->
        changeset

      raw when is_binary(raw) ->
        fname = raw |> String.trim() |> String.split("?") |> List.first() |> Path.basename()

        if VoxGuild.Security.valid_media_filename?(fname) do
          animated = String.ends_with?(String.downcase(fname), ".gif")

          changeset
          |> put_change(:image_url, fname)
          |> put_change(:is_animated, animated)
        else
          add_error(changeset, :image_url, "arquivo de emoji/GIF inválido")
        end
    end
  end

  def to_json(%__MODULE__{} = a) do
    %{
      id: a.id,
      name: a.name,
      rawFilename: a.image_url,
      imageUrl: VoxGuild.Security.sign_media_path(a.image_url),
      isAnimated: a.is_animated == true,
      kind: a.kind || "EMOJI",
      creatorId: a.creator_id,
      serverId: a.server_id,
      reactionToken: "ce:#{a.id}:#{a.name}:#{a.image_url}",
      createdAt: a.inserted_at
    }
  end
end
