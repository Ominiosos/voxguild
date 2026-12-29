defmodule VoxGuildWeb.FallbackController do
  use Phoenix.Controller

  def call(conn, {:error, %Ecto.Changeset{} = changeset}) do
    errors =
      Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
        Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
          opts
          |> Enum.find_value(key, fn {k, v} -> if Atom.to_string(k) == key, do: v end)
          |> to_string()
        end)
      end)

    conn
    |> put_status(:unprocessable_entity)
    |> json(%{error: "validation_failed", details: errors})
  end

  def call(conn, {:error, :not_found}) do
    conn |> put_status(:not_found) |> json(%{error: "not_found"})
  end

  def call(conn, {:error, :invite_not_found}) do
    conn |> put_status(:not_found) |> json(%{error: "Código de convite não encontrado."})
  end

  def call(conn, {:error, :forbidden}) do
    conn |> put_status(:forbidden) |> json(%{error: "forbidden"})
  end

  def call(conn, {:error, :invalid_credentials}) do
    conn |> put_status(:unauthorized) |> json(%{error: "E-mail ou senha inválidos."})
  end

  def call(conn, {:error, :invalid_current_password}) do
    conn |> put_status(:unauthorized) |> json(%{error: "A senha atual informada está incorreta."})
  end

  def call(conn, {:error, :dms_disabled}) do
    conn
    |> put_status(:forbidden)
    |> json(%{
      error: "Este usuário desativou novas mensagens diretas nas configurações de privacidade."
    })
  end

  def call(conn, {:error, :user_not_found}) do
    conn
    |> put_status(:not_found)
    |> json(%{error: "Usuário não encontrado. Confira o @usuário digitado."})
  end

  def call(conn, {:error, :cannot_friend_self}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Você não pode enviar um pedido de amizade para si mesmo."})
  end

  def call(conn, {:error, :cannot_send_friend_request}) do
    conn
    |> put_status(:forbidden)
    |> json(%{error: "Não foi possível enviar o pedido de amizade para este usuário."})
  end

  def call(conn, {:error, :owner_cannot_leave}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "O Grão-Mestre fundador não pode abandonar o próprio santuário; dissolva-o nas configurações se desejar."})
  end

  def call(conn, {:error, :cannot_delete_last_channel}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "O santuário precisa manter pelo menos uma câmara ativa."})
  end

  def call(conn, {:error, :empty_message}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "A mensagem não pode ficar vazia."})
  end

  def call(conn, {:error, {:bad_roll, reason}}) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: reason})
  end

  def call(conn, {:error, reason}) when is_atom(reason) do
    conn |> put_status(:bad_request) |> json(%{error: Atom.to_string(reason)})
  end
end
