# Repairs mixed Erlang OTP 28 + OTP 29 installation in "C:/Program Files/Erlang OTP/lib"
# by filtering :code.get_path() down to OTP 28's installed_application_versions.
otp_root = "C:/Program Files/Erlang OTP"
versions_file = "#{otp_root}/releases/28/installed_application_versions"

if File.exists?(versions_file) and to_string(:erlang.system_info(:version)) |> String.starts_with?("16.") do
  for app <- [:ssl, :public_key, :crypto, :asn1, :inets, :syntax_tools, :compiler] do
    Application.stop(app)
    Application.unload(app)
  end

  allowed_dirs =
    versions_file
    |> File.read!()
    |> String.split(~r/\r?\n/, trim: true)
    |> MapSet.new()

  cleaned_paths =
    for char_path <- :code.get_path(),
        str_path = char_path |> to_string() |> String.replace("\\", "/"),
        keep? =
          (case Regex.run(~r{/lib/([^/]+)/ebin$}, str_path) do
             [_, app_ver] ->
               if String.contains?(String.downcase(str_path), "erlang otp/lib/") do
                 MapSet.member?(allowed_dirs, app_ver)
               else
                 true
               end

             _ ->
               true
           end),
        keep? do
      char_path
    end

  otp28_ebins =
    for app_ver <- allowed_dirs,
        ebin = "#{otp_root}/lib/#{app_ver}/ebin",
        File.dir?(ebin) do
      String.to_charlist(ebin)
    end

  :code.set_path(Enum.uniq(otp28_ebins ++ cleaned_paths))

  for mod <- [:compile, :beam_ssa_bool, :pubkey_os_cacerts, :public_key, :crypto] do
    :code.purge(mod)
    :code.delete(mod)
  end
end

elixir_lib = "C:/ProgramData/chocolatey/lib/elixir/tools/lib"

for app <- ["eex", "ex_unit", "iex", "logger", "mix"] do
  ebin = "#{elixir_lib}/#{app}/ebin"
  if File.dir?(ebin), do: :code.add_patha(String.to_charlist(ebin))
end

Mix.start()
Mix.CLI.main()
