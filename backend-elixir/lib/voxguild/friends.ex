defmodule VoxGuild.Friends do
  @moduledoc """
  Discord-style Friendship & Block system:
  - Send friend request by `@handle` or `userId`
  - Auto-accept mutual pending requests
  - Accept / Decline / Remove / Block / Unblock
  - Real-time broadcast notifications over Phoenix PubSub
  """
  import Ecto.Query
  alias VoxGuild.Accounts.User
  alias VoxGuild.Friends.Friendship
  alias VoxGuild.Repo

  def list_overview(%User{id: me_id}) do
    rows =
      Friendship
      |> where([f], f.requester_id == ^me_id or f.addressee_id == ^me_id)
      |> preload([:requester, :addressee])
      |> order_by([f], desc: f.updated_at)
      |> Repo.all()

    {friends, incoming, outgoing, blocked} =
      Enum.reduce(rows, {[], [], [], []}, fn f, {fr, inc, out, blk} ->
        peer = if f.requester_id == me_id, do: f.addressee, else: f.requester

        if is_nil(peer) do
          {fr, inc, out, blk}
        else
          case {f.status, f.requester_id == me_id} do
            {"ACCEPTED", _} ->
              {[serialize_entry(f, peer, "FRIEND") | fr], inc, out, blk}

            {"PENDING", false} ->
              {fr, [serialize_entry(f, peer, "INCOMING") | inc], out, blk}

            {"PENDING", true} ->
              {fr, inc, [serialize_entry(f, peer, "OUTGOING") | out], blk}

            {"BLOCKED", true} ->
              {fr, inc, out, [serialize_entry(f, peer, "BLOCKED") | blk]}

            {"BLOCKED", false} ->
              # Hide users who blocked me
              {fr, inc, out, blk}

            _ ->
              {fr, inc, out, blk}
          end
        end
      end)

    %{
      friends: Enum.reverse(friends),
      incomingRequests: Enum.reverse(incoming),
      outgoingRequests: Enum.reverse(outgoing),
      blocked: Enum.reverse(blocked)
    }
  end

  def send_request(%User{id: me_id} = me, params) do
    with {:ok, %User{} = target} <- resolve_target_user(params),
         true <- target.id != me_id || {:error, :cannot_friend_self} do
      existing = find_between(me_id, target.id)

      case existing do
        nil ->
          with {:ok, created} <-
                 %Friendship{}
                 |> Friendship.changeset(%{
                   requester_id: me_id,
                   addressee_id: target.id,
                   status: "PENDING"
                 })
                 |> Repo.insert() do
            notify_pair(me_id, target.id, "request_sent", me)
            {:ok, %{status: "PENDING", entry: serialize_entry(created, target, "OUTGOING")}}
          end

        %Friendship{status: "ACCEPTED"} = f ->
          {:ok, %{status: "ALREADY_FRIENDS", entry: serialize_entry(f, target, "FRIEND")}}

        %Friendship{status: "BLOCKED", requester_id: ^me_id} = f ->
          with {:ok, updated} <-
                 f
                 |> Friendship.changeset(%{status: "PENDING"})
                 |> Repo.update() do
            notify_pair(me_id, target.id, "request_sent", me)
            {:ok, %{status: "PENDING", entry: serialize_entry(updated, target, "OUTGOING")}}
          end

        %Friendship{status: "BLOCKED"} ->
          {:error, :cannot_send_friend_request}

        %Friendship{status: "PENDING", requester_id: ^me_id} = f ->
          {:ok, %{status: "ALREADY_SENT", entry: serialize_entry(f, target, "OUTGOING")}}

        %Friendship{status: "PENDING", addressee_id: ^me_id} = f ->
          # Mutual request -> auto-accept!
          with {:ok, accepted} <-
                 f
                 |> Friendship.changeset(%{status: "ACCEPTED"})
                 |> Repo.update() do
            notify_pair(me_id, target.id, "request_accepted", me)
            {:ok, %{status: "ACCEPTED", entry: serialize_entry(accepted, target, "FRIEND")}}
          end
      end
    else
      {:error, reason} -> {:error, reason}
    end
  end

  def accept_request(%User{id: me_id} = me, friendship_id) do
    case Repo.get(Friendship, friendship_id) |> Repo.preload([:requester, :addressee]) do
      %Friendship{addressee_id: ^me_id, status: "PENDING"} = f ->
        with {:ok, updated} <- f |> Friendship.changeset(%{status: "ACCEPTED"}) |> Repo.update() do
          notify_pair(me_id, f.requester_id, "request_accepted", me)
          {:ok, serialize_entry(updated, f.requester, "FRIEND")}
        end

      %Friendship{status: "ACCEPTED"} = f when f.requester_id == me_id or f.addressee_id == me_id ->
        peer = if f.requester_id == me_id, do: f.addressee, else: f.requester
        {:ok, serialize_entry(f, peer, "FRIEND")}

      nil ->
        {:error, :not_found}

      _ ->
        {:error, :forbidden}
    end
  end

  def remove_or_decline(%User{id: me_id} = me, friendship_id) do
    case Repo.get(Friendship, friendship_id) do
      nil ->
        {:error, :not_found}

      %Friendship{} = f when f.requester_id == me_id or f.addressee_id == me_id ->
        # Only the blocker themselves can unblock a BLOCKED record
        if f.status == "BLOCKED" and f.requester_id != me_id do
          {:error, :forbidden}
        else
          other_id = if f.requester_id == me_id, do: f.addressee_id, else: f.requester_id
          {:ok, _} = Repo.delete(f)
          notify_pair(me_id, other_id, "friendship_removed", me)
          :ok
        end

      _ ->
        {:error, :forbidden}
    end
  end

  def block_user(%User{id: me_id} = me, target_user_id) when is_binary(target_user_id) do
    cond do
      target_user_id == me_id ->
        {:error, :cannot_friend_self}

      true ->
        case Repo.get(User, target_user_id) do
          nil ->
            {:error, :user_not_found}

          %User{} = target ->
            case find_between(me_id, target.id) do
              nil ->
                with {:ok, created} <-
                       %Friendship{}
                       |> Friendship.changeset(%{
                         requester_id: me_id,
                         addressee_id: target.id,
                         status: "BLOCKED"
                       })
                       |> Repo.insert() do
                  notify_pair(me_id, target.id, "friendship_blocked", me)
                  {:ok, serialize_entry(created, target, "BLOCKED")}
                end

              %Friendship{} = f ->
                {:ok, _} = Repo.delete(f)

                with {:ok, created} <-
                       %Friendship{}
                       |> Friendship.changeset(%{
                         requester_id: me_id,
                         addressee_id: target.id,
                         status: "BLOCKED"
                       })
                       |> Repo.insert() do
                  notify_pair(me_id, target.id, "friendship_blocked", me)
                  {:ok, serialize_entry(created, target, "BLOCKED")}
                end
            end
        end
    end
  end

  defp find_between(user_a, user_b) do
    Friendship
    |> where(
      [f],
      (f.requester_id == ^user_a and f.addressee_id == ^user_b) or
        (f.requester_id == ^user_b and f.addressee_id == ^user_a)
    )
    |> limit(1)
    |> Repo.one()
  end

  defp resolve_target_user(%{"userId" => uid}) when is_binary(uid) and uid != "" do
    case Repo.get(User, String.trim(uid)) do
      %User{} = u -> {:ok, u}
      nil -> {:error, :user_not_found}
    end
  end

  defp resolve_target_user(%{"user_id" => uid}) when is_binary(uid) and uid != "" do
    resolve_target_user(%{"userId" => uid})
  end

  defp resolve_target_user(params) do
    raw_handle =
      (params["handle"] || params["username"] || params["query"] || "")
      |> to_string()
      |> String.trim()
      |> String.trim_leading("@")

    cleaned_lower = String.downcase(raw_handle)

    cond do
      cleaned_lower == "" ->
        {:error, :user_not_found}

      true ->
        by_handle =
          User
          |> where([u], fragment("lower(?)", u.handle) == ^cleaned_lower)
          |> limit(1)
          |> Repo.one()

        case by_handle do
          %User{} = u ->
            {:ok, u}

          nil ->
            # Convenience fallback: exact case-insensitive display_name match if unique
            matches =
              User
              |> where([u], fragment("lower(?)", u.display_name) == ^cleaned_lower)
              |> limit(2)
              |> Repo.all()

            case matches do
              [%User{} = single] -> {:ok, single}
              _ -> {:error, :user_not_found}
            end
        end
    end
  end

  defp serialize_entry(%Friendship{} = f, %User{} = peer, relation) do
    %{
      id: f.id,
      relation: relation,
      status: f.status,
      since: f.updated_at || f.inserted_at,
      user: User.public_json(peer)
    }
  end

  defp notify_pair(actor_id, target_id, action, %User{} = actor) do
    if Process.whereis(VoxGuild.PubSub) do
      VoxGuildWeb.Endpoint.broadcast("presence:lobby", "friendship_updated", %{
        action: action,
        actorId: actor_id,
        targetId: target_id,
        actorName: actor.display_name,
        actorHandle: actor.handle
      })
    end
  end
end
