FROM golang:1.24-alpine AS build

RUN apk add --no-cache git ca-certificates

WORKDIR /src
COPY go.mod go.sum* ./
RUN go mod download || true

COPY . .
RUN go mod tidy && CGO_ENABLED=0 GOOS=linux go build -o /out/voxguild-sfu ./cmd/sfu

FROM alpine:3.20
RUN apk add --no-cache ca-certificates
COPY --from=build /out/voxguild-sfu /usr/local/bin/voxguild-sfu

EXPOSE 7880
EXPOSE 50000-50100/udp

ENTRYPOINT ["/usr/local/bin/voxguild-sfu"]
