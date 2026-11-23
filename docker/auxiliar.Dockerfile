FROM alpine:3.23
USER 65534:65534
CMD ["tail", "-f", "/dev/null"]
