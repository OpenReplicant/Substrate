#!/bin/sh
# One HTTP request on stdin, answered as Graphboard answers when it finds nothing. run.sh starts it, by nc, in its container.
cr=$(printf '\r') n=0
while IFS= read -r line; do
  line=${line%"$cr"}
  [ -n "$line" ] || break
  case $line in [Cc]ontent-[Ll]ength:*) n=${line#*:} ;; esac
done
head -c $((n)) >/dev/null
printf 'HTTP/1.1 200 OK\r\ncontent-type: application/json\r\ncontent-length: 26\r\nconnection: close\r\n\r\n{"named":[],"passages":[]}'
