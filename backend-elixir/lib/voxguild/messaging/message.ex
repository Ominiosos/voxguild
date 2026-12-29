defmodule VoxGuild.Messaging.Message do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "messages" do
    field :content, :string, default: ""
    field :image_url, :string
    field :attachment_url, :string
    field :attachment_name, :string
    field :reply_to_message_id, :binary_id
    field :reply_to_author_name, :string
    field :reply_to_preview, :string
    field :parent_message_id, :binary_id
    field :thread_title, :string
    field :pinned, :boolean, default: false
    field :pinned_at, :utc_datetime
    field :poll_data, :map
    field :roll_data, :map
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
      :attachment_url,
      :attachment_name,
      :reply_to_message_id,
      :reply_to_author_name,
      :reply_to_preview,
      :parent_message_id,
      :thread_title,
      :pinned,
      :pinned_at,
      :poll_data,
      :roll_data,
      :reactions,
      :edited
    ])
    |> validate_required([:channel_id, :author_id])
    |> validate_length(:content, max: 4000)
    |> validate_length(:thread_title, max: 80)
    |> validate_length(:attachment_name, max: 120)
    |> sanitize_media_ref(:image_url)
    |> sanitize_media_ref(:attachment_url)
    |> validate_not_empty()
  end

  defp sanitize_media_ref(changeset, field) do
    case get_change(changeset, field) do
      nil ->
        changeset

      raw when is_binary(raw) ->
        trimmed = String.trim(raw)

        cond do
          trimmed == "" ->
            put_change(changeset, field, nil)

          String.starts_with?(trimmed, "https://") and String.length(trimmed) <= 1024 ->
            put_change(changeset, field, trimmed)

          true ->
            fname = trimmed |> String.split("?") |> List.first() |> Path.basename()

            if VoxGuild.Security.valid_media_filename?(fname) do
              put_change(changeset, field, fname)
            else
              add_error(changeset, field, "referência de mídia inválida")
            end
        end
    end
  end

  defp validate_not_empty(changeset) do
    content = get_field(changeset, :content) |> to_string() |> String.trim()
    image = get_field(changeset, :image_url)
    attachment = get_field(changeset, :attachment_url)
    poll = get_field(changeset, :poll_data)
    roll = get_field(changeset, :roll_data)

    has_media =
      (is_binary(image) and String.trim(image) != "") or
        (is_binary(attachment) and String.trim(attachment) != "") or
        is_map(poll) or
        is_map(roll)

    if content == "" and not has_media do
      add_error(changeset, :content, "não pode ficar vazia")
    else
      changeset
    end
  end

  def to_json(%__MODULE__{author: author} = m, role_meta \\ %{}, extra \\ %{}) do
    effective_name =
      case role_meta[:nickname] do
        n when is_binary(n) and n != "" -> n
        _ -> (author && author.display_name) || "Iniciado"
      end

    effective_photo = role_meta[:server_avatar_url] || (author && author.photo_url)

    %{
      id: m.id,
      channelId: m.channel_id,
      channelName: extra[:channel_name],
      authorId: m.author_id,
      authorName: effective_name,
      authorHandle: (author && author.handle) || "",
      authorAvatarColor: (author && author.avatar_color) || "#FFC400",
      authorPhotoUrl: VoxGuild.Security.sign_media_path(effective_photo),
      authorAvatarFrame: (author && author.avatar_frame) || "none",
      authorRoleName: role_meta[:name],
      authorRoleColor: role_meta[:color],
      content: m.content || "",
      imageUrl: VoxGuild.Security.sign_media_path(m.image_url),
      attachmentUrl: VoxGuild.Security.sign_media_path(m.attachment_url),
      attachmentName: m.attachment_name,
      replyToMessageId: m.reply_to_message_id,
      replyToAuthorName: m.reply_to_author_name,
      replyToPreview: m.reply_to_preview,
      parentMessageId: m.parent_message_id,
      threadTitle: m.thread_title,
      threadReplyCount: extra[:thread_reply_count] || 0,
      pinned: m.pinned || false,
      pinnedAt: m.pinned_at,
      pollData: m.poll_data,
      rollData: m.roll_data,
      reactions: VoxGuild.Media.sign_reactions_for_json(m.reactions || %{}),
      edited: m.edited || false,
      createdAt: m.inserted_at,
      updatedAt: m.updated_at
    }
  end
end
