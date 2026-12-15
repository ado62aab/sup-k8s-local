FROM alpine:3.24
RUN apk add --no-cache git busybox-extras
COPY git-cgi /www/cgi-bin/git
RUN chmod 0555 /www/cgi-bin/git
EXPOSE 8080
CMD ["/bin/busybox-extras", "httpd", "-f", "-p", "8080", "-h", "/www"]
