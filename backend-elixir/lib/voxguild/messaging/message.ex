defmodule VoxGuild.Messaging.Message do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "messages" do
    field :content, :string, default: ""
    field :image_url, :string
    field :reply_to_message_id, :binary_id
    field :reply_to_author_name, :string
    field :reply_to_preview, :string
    field :reactions, :map, default: %{}
    field :edited, :boolean, default: false

    belongs_to :channel, VoxGuild.Communities.Channel
    belongs_to :author, VoxGuild.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(msg, attrs) do
    msg
    |> cast(attrs, [
      :channel_id,
      :author_id,
      :content,
      :image_url,
      :reply_to_message_id,
      :reply_to_author_name,
      :reply_to_preview,
      :reactions,
      :edited
    ])
    |> validate_required([:channel_id, :author_id])
    |> validate_length(:content, max: 4000)
    |> sanitize_image_ref()
    |> validate_not_empty()
  end

  defp sanitize_image_ref(changeset) do
    case get_change(changeset, :image_url) do
      nil ->
        changeset

      raw when is_binary(raw) ->
        trimmed = String.trim(raw)

        cond do
          trimmed == "" ->
            put_change(changeset, :image_url, nil)

          String.starts_with?(trimmed, "https://") and String.length(trimmed) <= 1024 ->
            put_change(changeset, :image_url, trimmed)

          true ->
            fname = trimmed |> String.split("?") |> List.first() |> Path.basename()

            if VoxGuild.Security.valid_media_filename?(fname) do
              put_change(changeset, :image_url, fname)
            else
              add_error(changeset, :image_url, "referência de mídia inválida")
            end
        end
    end
  end

  defp validate_not_empty(changeset) do
    content = get_field(changeset, :content) |> to_string() |> String.trim()
    image = get_field(changeset, :image_url)

    if content == "" and (is_nil(image) or String.trim(image) == "") do
      add_error(changeset, :content, "cannot be empty without an image")
    else
      changeset
    end
  end

  def to_json(%__MODULE__{author: author} = m, role_meta \\ %{}) do
    effective_name =
      case role_meta[:nickname] do
        n when is_binary(n) and n != "" -> n
        _ -> (author && author.display_name) || "Usuário"
      end

    effective_photo = role_meta[:server_avatar_url] || (author && author.photo_url)

    %{
      id: m.id,
      channelId: m.channel_id,
      authorId: m.author_id,
      authorName: effective_name,
      authorHandle: author && author.handle || "",
      authorAvatarColor: author && author.avatar_color || "#5865F2",
      authorPhotoUrl: VoxGuild.Security.sign_media_path(effective_photo),
      authorAvatarFrame: (author && author.avatar_frame) || "none",
      authorRoleName: role_meta[:name],
      authorRoleColor: role_meta[:color],
      content: m.content,
      imageUrl: VoxGuild.Security.sign_media_path(m.image_url),
      replyToMessageId: m.reply_to_message_id,
      replyToAuthorName: m.reply_to_author_name,
      replyToPreview: m.reply_to_preview,
      reactions: VoxGuild.Media.sign_reactions_for_json(m.reactions || %{}),
      edited: m.edited,
      createdAt: m.inserted_at,
      updatedAt: m.updated_at
    }
  end
end
