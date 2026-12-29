defmodule VoxGuild.Communities.ServerMember do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "server_members" do
    field :nickname, :string
    field :server_avatar_url, :string
    field :server_banner_url, :string

    belongs_to :server, VoxGuild.Communities.Server
    belongs_to :user, VoxGuild.Accounts.User
    belongs_to :role, VoxGuild.Communities.ServerRole

    timestamps(type: :utc_datetime)
  end

  def changeset(member, attrs) do
    member
    |> cast(attrs, [:server_id, :user_id, :role_id, :nickname, :server_avatar_url, :server_banner_url])
    |> validate_required([:server_id, :user_id])
    |> validate_length(:nickname, max: 40)
    |> unique_constraint([:server_id, :user_id])
  end

  def server_profile_changeset(member, attrs) do
    member
    |> cast(attrs, [:nickname, :server_avatar_url, :server_banner_url])
    |> update_change(:nickname, fn n ->
      case is_binary(n) && String.trim(n) do
        "" -> nil
        false -> nil
        s -> s
      end
    end)
    |> validate_length(:nickname, max: 40)
    |> sanitize_media(:server_avatar_url)
    |> sanitize_media(:server_banner_url)
  end

  defp sanitize_media(changeset, field) do
    case Map.fetch(changeset.changes, field) do
      :error ->
        changeset

      {:ok, nil} ->
        changeset

      {:ok, raw} when is_binary(raw) ->
        trimmed = String.trim(raw)

        if trimmed == "" do
          put_change(changeset, field, nil)
        else
          fname = trimmed |> String.split("?") |> List.first() |> Path.basename()

          if VoxGuild.Security.valid_media_filename?(fname) do
            put_change(changeset, field, fname)
          else
            add_error(changeset, field, "mídia inválida")
          end
        end
    end
  end

  def to_json(%__MODULE__{user: u, role: r} = m, owner_id \\ nil, viewer_user_id \\ nil) do
    is_owner = owner_id != nil && m.user_id == owner_id
    nick = if is_binary(m.nickname) and String.trim(m.nickname) != "", do: String.trim(m.nickname), else: nil
    effective_name = nick || u.display_name
    effective_photo = m.server_avatar_url || u.photo_url
    effective_banner = m.server_banner_url || u.banner_url
    preferred = u.status || "ONLINE"

    live_status =
      if viewer_user_id != nil and m.user_id == viewer_user_id do
        preferred
      else
        VoxGuildWeb.Presence.effective_status(u.id, preferred)
      end

    %{
      id: m.id,
      userId: m.user_id,
      serverId: m.server_id,
      displayName: effective_name,
      globalDisplayName: u.display_name,
      nickname: nick,
      handle: u.handle,
      avatarColor: u.avatar_color || "#FFC400",
      photoUrl: VoxGuild.Security.sign_media_path(effective_photo),
      serverAvatarUrl: VoxGuild.Security.sign_media_path(m.server_avatar_url),
      bannerColor: u.banner_color || u.avatar_color || "#010813",
      bannerUrl: VoxGuild.Security.sign_media_path(effective_banner),
      serverBannerUrl: VoxGuild.Security.sign_media_path(m.server_banner_url),
      bannerStyle: u.banner_style || "solid",
      profileFlag: u.profile_flag || "",
      avatarFrame: u.avatar_frame || "none",
      bio: u.bio || "",
      pronouns: u.pronouns || "",
      status: live_status,
      statusEmoji: u.status_emoji || "",
      customStatus: u.custom_status,
      isOwner: is_owner,
      roleId: r && r.id,
      roleName: if(r, do: r.name, else: "Membro"),
      roleColor: if(r, do: r.color_hex, else: "#949BA4"),
      rolePriority: if(r, do: r.priority, else: 0),
      canManageChannels: is_owner || (r != nil && r.can_manage_channels),
      canManageRoles: is_owner || (r != nil && r.can_manage_roles),
      canModerateMessages: is_owner || (r != nil && r.can_moderate_messages),
      canKickMembers: is_owner || (r != nil && r.can_kick_members),
      joinedAt: m.inserted_at
    }
  end
end
