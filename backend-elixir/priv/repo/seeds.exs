# Idempotent seed script for local development.
alias VoxGuild.{Accounts, Communities, Messaging, Repo}
alias VoxGuild.Accounts.User

unless Repo.get_by(User, email: "admin@voxguild.app") do
  {:ok, founder} =
    Accounts.register_user(%{
      "email" => "admin@voxguild.app",
      "password" => "voxguild123",
      "display_name" => "Leruya",
      "handle" => "leruya",
      "avatar_color" => "#5865F2",
      "custom_status" => "Construindo o VoxGuild"
    })

  {:ok, server} =
    Communities.create_server(founder, %{
      "name" => "VoxGuild HQ",
      "description" => "Servidor oficial da comunidade VoxGuild em Elixir, Go e Flutter.",
      "icon_initials" => "VG",
      "accent_color" => "#5865F2",
      "invite_code" => "VOXHQ1",
      "skip_default_channels" => true
    })

  {:ok, general} =
    Communities.create_channel(founder, server.id, %{
      "name" => "geral",
      "type" => "TEXT",
      "topic" => "Bate-papo geral da comunidade"
    })

  {:ok, _} =
    Communities.create_channel(founder, server.id, %{
      "name" => "anuncios",
      "type" => "TEXT",
      "topic" => "Novidades e atualizações do VoxGuild"
    })

  {:ok, _} =
    Communities.create_channel(founder, server.id, %{
      "name" => "Lobby de Voz",
      "type" => "VOICE",
      "topic" => "Sala aberta com WebRTC SFU em Go"
    })

  {:ok, _} =
    Communities.create_channel(founder, server.id, %{
      "name" => "Squad PTT",
      "type" => "VOICE",
      "topic" => "Sala tática com Push-to-Talk"
    })

  {:ok, _} =
    Messaging.create_message(founder, general.id, %{
      "content" => "Bem-vindo ao **VoxGuild**! Backend Elixir Phoenix + Voz WebRTC Go + Cliente Flutter prontos."
    })

  IO.puts("Seed concluído! Login: admin@voxguild.app / voxguild123 | Convite: #{server.invite_code}")
end
