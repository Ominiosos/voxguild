FROM elixir:1.18-alpine AS build

RUN apk add --no-cache build-base git

WORKDIR /app
ENV MIX_ENV=prod

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock* ./
RUN mix deps.get --only prod
RUN mix deps.compile

COPY config config
COPY priv priv
COPY lib lib
RUN mix compile
RUN mix release

FROM elixir:1.18-alpine AS runtime
RUN apk add --no-cache libstdc++ openssl ncurses-libs ca-certificates

WORKDIR /app
ENV MIX_ENV=prod
ENV PHX_SERVER=true

COPY --from=build /app/_build/prod/rel/voxguild ./
RUN mkdir -p /app/priv/uploads
COPY --from=build /app/priv/uploads /app/priv/uploads

EXPOSE 4000
CMD ["sh", "-c", "/app/bin/voxguild eval 'VoxGuild.Release.migrate_and_seed()' && /app/bin/voxguild start"]
