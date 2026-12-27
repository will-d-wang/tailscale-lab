FROM headscale/headscale:0.29.9 AS hs
FROM alpine:3.22
RUN apk add --no-cache bash iproute2 iptables tcpdump curl jq openssl iputils-ping procps conntrack-tools busybox-extras
COPY --from=hs /ko-app/headscale /usr/local/bin/headscale
ENV PATH=/lab/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
CMD ["sleep","infinity"]
