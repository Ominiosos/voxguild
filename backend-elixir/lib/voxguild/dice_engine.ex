defmodule VoxGuild.DiceEngine do
  @moduledoc """
  Server-verified cryptographic RPG dice & occult oracle engine for BadRolls (by Ominiosos).
  Supports standard tabletop formulas (`1d20+5`, `4d6kh3`, `2d20kl1`, `2d8-1`),
  Vampire: The Masquerade 5e d10 pools with Hunger Dice (`/vtm 6 2 3`),
  and the 22 Major Entities Oracle (`/omen`).
  """

  @crit_quotes [
    "As 22 Entidades Maiores aplaudiram em silêncio desconfortável.",
    "O Olho Dourado piscou. O RH Oculto arquivou sua sobrevivência temporária.",
    "Sucesso absurdo. O Departamento de Conspirações suspeita de pacto não declarado.",
    "20 Natural. Até os anciões da Camarilla fingiram que já sabiam que ia dar certo.",
    "A realidade dobrou a seu favor. Aproveite antes que cobrem juros sanguíneos."
  ]

  @fumble_quotes [
    "1 Natural. O RH da Ominiosos já emitiu seu atestado de óbito cármico.",
    "Falha Crítica. As 56 Entidades Menores estão rindo da sua ficha neste exato segundo.",
    "Desastre absoluto. Nem um advogado do submundo salva essa jogada.",
    "BadRolls em estado puro: você tropeçou no próprio manto ritualístico.",
    "1 Natural. Sugerimos queimar os dados e culpar interferência astral."
  ]

  @normal_high_quotes [
    "Resultado limpo. Nenhuma anomalia paranormal detectada pelo conselho.",
    "Os ossos rolaram a seu favor desta vez.",
    "Aprovado pela burocracia secreta da meia-noite."
  ]

  @normal_low_quotes [
    "Medíocre, porém tecnicamente não fatal. Ainda.",
    "Os presságios estão de mau humor hoje.",
    "Resultado suspeito. O conselho recomenda cautela e café preto."
  ]

  @major_entities [
    "I. O Sussurro da Meia-Noite",
    "II. A Escriba de Sangue Seco",
    "III. O Auditor do Abismo",
    "IV. A Máscara de Cera",
    "V. O Relojoeiro Cego",
    "VI. Os Amantes de Vidro",
    "VII. A Carruagem Sem Cavalos",
    "VIII. A Balança de Ossos",
    "IX. O Eremita do Subsolo 4",
    "X. A Roda da Falha Crítica",
    "XI. A Fome Silenciosa",
    "XII. O Enforcado de Gravata",
    "XIII. A Demissão Voluntária (Morte)",
    "XIV. A Alquimia Duvidosa",
    "XV. O Contrato em Letras Miúdas",
    "XVI. A Torre Corporativa",
    "XVII. O Olho Que Tudo Vê",
    "XVIII. A Lua de Mercúrio",
    "XIX. O Eclipse Dourado",
    "XX. O Julgamento Interno",
    "XXI. A Conspiração Global",
    "XXII. O Estagiário Sacrificável"
  ]

  @doc """
  Inspects message content and optional explicit `roll_formula` param.
  Returns `{cleaned_content, roll_data_map | nil}` or `{:error, message}`.
  """
  def maybe_evaluate(content, explicit_formula \\ nil) do
    trimmed = to_string(content || "") |> String.trim()
    explicit = to_string(explicit_formula || "") |> String.trim()

    cond do
      explicit != "" ->
        case evaluate_command(explicit) do
          {:ok, roll_map} ->
            label = if trimmed == "", do: "Rolagem Ritual (#{roll_map["formula"]})", else: trimmed
            {:ok, label, roll_map}

          {:error, reason} ->
            {:error, reason}
        end

      String.starts_with?(trimmed, "/roll ") or String.starts_with?(trimmed, "/r ") ->
        rest =
          trimmed
          |> String.replace(~r/^\/(roll|r)\s+/i, "")
          |> String.trim()

        case evaluate_standard_with_label(rest) do
          {:ok, roll_map, label} ->
            display = if label != "", do: label, else: "Rolou #{roll_map["formula"]}"
            {:ok, display, roll_map}

          {:error, reason} ->
            {:error, reason}
        end

      trimmed in ["/roll", "/r"] ->
        {:ok, roll_map, _} = evaluate_standard_with_label("1d20")
        {:ok, "Rolou 1d20", roll_map}

      String.starts_with?(trimmed, "/vtm") ->
        rest = trimmed |> String.replace(~r/^\/vtm\s*/i, "") |> String.trim()

        case evaluate_vtm(rest) do
          {:ok, roll_map, label} ->
            display = if label != "", do: label, else: "Ritual de Sangue (#{roll_map["formula"]})"
            {:ok, display, roll_map}

          {:error, reason} ->
            {:error, reason}
        end

      String.starts_with?(trimmed, "/omen") or String.starts_with?(trimmed, "/oraculo") ->
        question = trimmed |> String.replace(~r/^\/(omen|oraculo)\s*/i, "") |> String.trim()
        roll_map = evaluate_omen()
        display = if question != "", do: question, else: "Consultou as 22 Entidades Maiores"
        {:ok, display, roll_map}

      true ->
        {:ok, content, nil}
    end
  end

  def evaluate_command(raw) do
    cond do
      String.starts_with?(String.downcase(raw), "vtm:") or
          String.starts_with?(String.downcase(raw), "/vtm") ->
        cleaned = raw |> String.replace(~r/^(\/vtm|vtm:)\s*/i, "")

        case evaluate_vtm(cleaned) do
          {:ok, map, _label} -> {:ok, map}
          err -> err
        end

      String.downcase(raw) in ["omen", "/omen"] ->
        {:ok, evaluate_omen()}

      true ->
        case evaluate_standard_with_label(raw) do
          {:ok, map, _label} -> {:ok, map}
          err -> err
        end
    end
  end

  defp evaluate_standard_with_label(input) do
    # Split formula token from optional trailing reason/label: e.g. "1d20+5 Furtividade noturna"
    case Regex.run(
           ~r/^(\d*d\d+(?:k[hl]\d+)?(?:[+-]\d+)?)\s*(.*)$/i,
           String.trim(input)
         ) do
      [_, expr, label] ->
        with {:ok, result} <- parse_and_roll_standard(expr) do
          {:ok, Map.put(result, "label", String.trim(label)), String.trim(label)}
        end

      _ ->
        {:error, "Fórmula inválida. Exemplos: /roll 1d20+4, /roll 4d6kh3 ou /vtm 6 2"}
    end
  end

  defp parse_and_roll_standard(expr) do
    case Regex.run(
           ~r/^(\d*)d(\d+)(?:(kh|kl)(\d+))?(?:([+-])(\d+))?$/i,
           String.downcase(String.trim(expr))
         ) do
      [_, count_str, sides_str | rest] ->
        count = if count_str == "", do: 1, else: String.to_integer(count_str)
        sides = String.to_integer(sides_str)
        {keep_mode, keep_str, sign_str, mod_str} = unpack_optional(rest)

        cond do
          count < 1 or count > 30 ->
            {:error, "Quantidade de dados deve ficar entre 1 e 30."}

          sides < 2 or sides > 1000 ->
            {:error, "Faces do dado devem ficar entre 2 e 1000."}

          true ->
            rolls = for _ <- 1..count, do: secure_uniform(sides)
            keep_n = if keep_str != "", do: min(count, max(1, String.to_integer(keep_str))), else: count

            kept_rolls =
              case keep_mode do
                "kh" -> rolls |> Enum.sort(:desc) |> Enum.take(keep_n)
                "kl" -> rolls |> Enum.sort(:asc) |> Enum.take(keep_n)
                _ -> rolls
              end

            modifier =
              case {sign_str, mod_str} do
                {"-", m} when m != "" -> -String.to_integer(m)
                {"+", m} when m != "" -> String.to_integer(m)
                _ -> 0
              end

            subtotal = Enum.sum(kept_rolls)
            total = subtotal + modifier

            # Detect Natural Max / Natural 1 on primary die (especially d20 / kept die)
            primary_natural =
              if keep_mode in ["kh", "kl"] or count == 1 do
                List.first(kept_rolls)
              else
                nil
              end

            is_crit = sides == 20 and primary_natural == 20
            is_fumble = sides == 20 and primary_natural == 1

            high_threshold = subtotal >= count * sides * 0.65

            quote =
              cond do
                is_crit -> Enum.random(@crit_quotes)
                is_fumble -> Enum.random(@fumble_quotes)
                high_threshold -> Enum.random(@normal_high_quotes)
                true -> Enum.random(@normal_low_quotes)
              end

            normalized_formula =
              "#{count}d#{sides}" <>
                if(keep_mode != "", do: "#{keep_mode}#{keep_n}", else: "") <>
                cond do
                  modifier > 0 -> "+#{modifier}"
                  modifier < 0 -> "#{modifier}"
                  true -> ""
                end

            {:ok,
             %{
               "mode" => "standard",
               "formula" => normalized_formula,
               "sides" => sides,
               "rolls" => rolls,
               "keptRolls" => kept_rolls,
               "modifier" => modifier,
               "total" => total,
               "isCrit" => is_crit,
               "isFumble" => is_fumble,
               "outcome" =>
                 cond do
                   is_crit -> "CRÍTICO SUPREMO"
                   is_fumble -> "FALHA MÓRBIDA"
                   true -> "ROLAGEM VERIFICADA"
                 end,
               "omenQuote" => quote
             }}
        end

      _ ->
        {:error, "Fórmula de dados inválida."}
    end
  end

  defp unpack_optional(list) do
    padded = list ++ ["", "", "", ""]
    [a, b, c, d | _] = padded
    {a || "", b || "", c || "", d || ""}
  end

  # Vampire: The Masquerade 5th Edition Pool: `/vtm <pool> [hunger=1] [difficulty=1] [label...]`
  defp evaluate_vtm(raw) do
    tokens = String.split(raw, ~r/\s+/, trim: true)

    {pool, hunger, diff, label} =
      case tokens do
        [] ->
          {5, 1, 2, ""}

        [p] ->
          {parse_int(p, 5), 1, 2, ""}

        [p, h] ->
          {parse_int(p, 5), parse_int(h, 1), 2, ""}

        [p, h, d | rest] ->
          case Integer.parse(d) do
            {d_int, ""} -> {parse_int(p, 5), parse_int(h, 1), d_int, Enum.join(rest, " ")}
            _ -> {parse_int(p, 5), parse_int(h, 1), 2, Enum.join([d | rest], " ")}
          end
      end

    cond do
      pool < 1 or pool > 25 ->
        {:error, "Parada de dados de Vampiro deve ter entre 1 e 25 dados."}

      diff < 1 or diff > 15 ->
        {:error, "Dificuldade deve ficar entre 1 e 15."}

      true ->
        eff_hunger = min(pool, max(0, hunger))
        normal_count = max(0, pool - eff_hunger)

        normal_rolls = if normal_count > 0, do: for(_ <- 1..normal_count, do: secure_uniform(10)), else: []
        hunger_rolls = if eff_hunger > 0, do: for(_ <- 1..eff_hunger, do: secure_uniform(10)), else: []

        all_rolls = normal_rolls ++ hunger_rolls
        tens = Enum.count(all_rolls, &(&1 == 10))
        hunger_tens = Enum.count(hunger_rolls, &(&1 == 10))
        hunger_ones = Enum.count(hunger_rolls, &(&1 == 1))

        base_hits = Enum.count(all_rolls, &(&1 >= 6))
        crit_pairs = div(tens, 2)
        total_successes = base_hits + crit_pairs * 2

        succeeded = total_successes >= diff
        messy_crit = succeeded and crit_pairs > 0 and hunger_tens > 0
        regular_crit = succeeded and crit_pairs > 0 and not messy_crit
        bestial_fail = not succeeded and hunger_ones > 0

        {outcome, quote} =
          cond do
            messy_crit ->
              {"CRÍTICO BESTIAL",
               "Você venceu, mas a Besta assumiu o volante. A Máscara acabou de trincar."}

            regular_crit ->
              {"CRÍTICO DA MÁSCARA",
               "Execução cirúrgica nas sombras. Nenhum mortal viu nada."}

            bestial_fail ->
              {"FALHA BESTIAL",
               "A Fome falou mais alto. Uma Compulsão sombria acaba de despertar."}

            succeeded ->
              {"SUCESSO NOTURNO",
               "Sangue frio. Você atingiu a dificuldade sem chamar a Inquisição."}

            true ->
              {"FALHA",
               "A noite não colaborou. Recue para o Elysium antes que piore."}
          end

        {:ok,
         %{
           "mode" => "vtm",
           "formula" => "Parada #{pool}d10 (Fome #{eff_hunger} • Dif #{diff})",
           "sides" => 10,
           "rolls" => normal_rolls,
           "hungerRolls" => hunger_rolls,
           "keptRolls" => all_rolls,
           "modifier" => 0,
           "difficulty" => diff,
           "total" => total_successes,
           "isCrit" => messy_crit or regular_crit,
           "isFumble" => bestial_fail,
           "isMessyCrit" => messy_crit,
           "isBestialFail" => bestial_fail,
           "outcome" => outcome,
           "omenQuote" => quote,
           "label" => label
         }, label}
    end
  end

  defp evaluate_omen do
    idx = secure_uniform(length(@major_entities))
    entity = Enum.at(@major_entities, idx - 1)
    inverted = secure_uniform(2) == 2

    quote =
      if inverted do
        "Presságio Invertido: prepare um álibi plausível e não assine pactos até o amanhecer."
      else
        "Presságio Direto: o Olho Dourado autoriza sua próxima decisão imprudente."
      end

    %{
      "mode" => "omen",
      "formula" => "Oráculo das 22 Entidades",
      "sides" => 22,
      "rolls" => [idx],
      "keptRolls" => [idx],
      "modifier" => 0,
      "total" => idx,
      "entityName" => entity <> if(inverted, do: " (Invertida)", else: ""),
      "isCrit" => not inverted and idx in [17, 19, 21],
      "isFumble" => inverted and idx in [10, 13, 16, 22],
      "outcome" => if(inverted, do: "PRESSÁGIO SOMBRIO", else: "PRESSÁGIO REVELADO"),
      "omenQuote" => quote
    }
  end

  defp parse_int(str, fallback) do
    case Integer.parse(to_string(str)) do
      {n, ""} -> n
      _ -> fallback
    end
  end

  # Cryptographically unbiased uniform integer in 1..sides
  defp secure_uniform(sides) when is_integer(sides) and sides >= 2 do
    limit = div(0x1_0000_0000, sides) * sides
    draw_unbiased(sides, limit)
  end

  defp draw_unbiased(sides, limit) do
    <<val::unsigned-big-32>> = :crypto.strong_rand_bytes(4)

    if val < limit do
      rem(val, sides) + 1
    else
      draw_unbiased(sides, limit)
    end
  end
end
