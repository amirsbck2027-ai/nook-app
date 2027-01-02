#!/bin/bash
# Waits for locked work on the branch android-in, does it, and puts the locked result on android-out.
# The key to open it is made here, for this run only, and never leaves this machine.
home=$PWD; box=$RUNNER_TEMP/line; mkdir -p $box && cd $box
openssl req -x509 -newkey rsa:3072 -nodes -keyout run.key -out run.pem -days 2 -subj "/CN=run" 2>/dev/null
url=$(git -C $home remote get-url origin)
auth=$(git -C $home config --get http.https://github.com/.extraheader)
g() { git -c "http.https://github.com/.extraheader=$auth" "$@"; }
put() { # branch, files
  local b=$1; shift; rm -rf out-$b; mkdir out-$b; cp "$@" out-$b/; (cd out-$b; git init -q -b $b; git config user.name nook; git config user.email nook@localhost; git add -A; git commit -qm "."; for i in 1 2 3; do g push -qf $url $b && break; sleep 3; done)
}
echo "$GITHUB_RUN_ID" > id.txt
put android-line run.pem id.txt
last=$(g ls-remote $url refs/heads/android-in | cut -f1); idle=$(date +%s); mkdir -p work
sudo chmod 666 /dev/kvm
while [ $(( $(date +%s) - idle )) -lt 4200 ]; do
  now=$(g ls-remote $url refs/heads/android-in | cut -f1)
  if [ -z "$now" ] || [ "$now" = "$last" ]; then sleep 4; continue; fi
  last=$now; rm -rf in; g clone -q --depth 1 -b android-in $url in || { last=; continue; }
  openssl cms -decrypt -binary -inform DER -in in/work.box -recip run.pem -inkey run.key -out work.tgz || continue
  rm -rf out; mkdir out
  tar xzf work.tgz -C work
  (cd work && OUT=$box/out timeout 2700 bash step.sh) > out/log.txt 2>&1; echo $? > out/result
  tar czf out.tgz out; openssl cms -encrypt -binary -aes-256-cbc -outform DER -in out.tgz -out out.box $home/me.pem
  # GitHub takes no file over 100 MB.
  rm -f part-*; split -b 45m out.box part-; echo $now > for.txt
  put android-out part-* for.txt
  idle=$(date +%s)
done
