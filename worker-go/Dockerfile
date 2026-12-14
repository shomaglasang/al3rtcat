FROM golang:1.24-alpine AS build

WORKDIR /src
COPY go.mod ./
COPY . .
RUN go mod tidy
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/alertcat-worker .

FROM alpine:3.21
RUN addgroup -S alertcat && adduser -S -G alertcat alertcat
COPY --from=build /out/alertcat-worker /usr/local/bin/alertcat-worker
COPY --from=build /out/alertcat-worker /usr/local/bin/send_notification
USER alertcat
ENTRYPOINT ["/usr/local/bin/alertcat-worker"]
