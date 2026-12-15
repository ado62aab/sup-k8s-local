FROM alpine:3.24
RUN apk add --no-cache git git-daemon busybox-extras \
    && test -x /usr/libexec/git-core/git-http-backend
COPY git-cgi /www/cgi-bin/git
RUN chmod 0555 /www/cgi-bin/git
EXPOSE 8080
CMD ["/bin/busybox-extras", "httpd", "-f", "-p", "8080", "-h", "/www"]
