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

  def call(conn, {:error, reason}) when is_atom(reason) do
    conn |> put_status(:bad_request) |> json(%{error: Atom.to_string(reason)})
  end
end
