FROM alpine:3.19
RUN apk add --no-cache \
    restic \
    postgresql-client \
    openssh-client \
    bash \
    curl \
    dcron \
    tzdata
ENV TZ=Europe/Paris
COPY scripts/ /backup/scripts/
RUN chmod +x /backup/scripts/*.sh
WORKDIR /backup
CMD ["/backup/scripts/entrypoint.sh"]