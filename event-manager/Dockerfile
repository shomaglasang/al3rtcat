FROM golang:1.24-alpine AS build

WORKDIR /src
COPY go.mod ./
COPY . .
RUN go mod tidy
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/event_manager .

FROM alpine:3.21
RUN apk add --no-cache tzdata
RUN addgroup -S alertcat && adduser -S -G alertcat alertcat
COPY --from=build /out/event_manager /usr/local/bin/event_manager
USER alertcat
ENTRYPOINT ["/usr/local/bin/event_manager"]
