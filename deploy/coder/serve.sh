#!/bin/sh
# The container's one program: takes a job on the socket, runs it (job.sh), and clears up before the next. While a job runs
# nothing listens, so a second one is refused at once; there is one local model to ask anyway.
sock=/run/coder/acp.sock
trap 'rm -f "$sock"; exit 0' TERM INT
while :; do
  kill -9 -1 2>/dev/null   # what the last job left running; not this shell, which is process 1
  find /work /tmp -mindepth 1 -delete 2>/dev/null
  rm -f "$sock"
  # nofork: the job has the connection itself, and it ends with the job
  socat "UNIX-LISTEN:$sock,mode=600" EXEC:"bash /coder/job.sh",nofork &
  wait $!
done
