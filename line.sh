#!/bin/bash
# key: makes a key for this run alone and shows its public half on the branch android-line.
# take: waits for the source that was locked with it on the branch android-in. build: builds it. give: puts the locked result on android-out.
home=$PWD; box=$RUNNER_TEMP/line; mkdir -p $box && cd $box
put() { # branch, files
  local b=$1; shift; rm -rf out-$b; mkdir out-$b; cp "$@" out-$b/; cd out-$b; git init -q -b $b; git config user.name nook; git config user.email nook@localhost; git add -A; git commit -qm "Run $GITHUB_RUN_ID"
  for i in 1 2 3; do git -c "http.https://github.com/.extraheader=$(git -C $home config --get http.https://github.com/.extraheader)" push -qf https://github.com/$GITHUB_REPOSITORY $b && break; sleep 3; done; cd ..
}
case $1 in
key)
  openssl req -x509 -newkey rsa:3072 -nodes -keyout run.key -out run.pem -days 1 -subj "/CN=run" 2>/dev/null
  echo "$GITHUB_SHA" > for.txt; put android-line run.pem for.txt ;;
take)
  for n in $(seq 100); do
    rm -rf in; git clone -q --depth 1 -b android-in https://github.com/$GITHUB_REPOSITORY in 2>/dev/null
    if [ "$(cat in/for.txt 2>/dev/null)" = "$GITHUB_SHA" ]; then
      openssl cms -decrypt -binary -inform DER -in in/work.box -recip run.pem -inkey run.key -out work.tgz && mkdir -p work out && tar xzf work.tgz -C work && rm run.key && exit 0
    fi; sleep 4
  done; echo "No source came."; exit 1 ;;
build)
  sudo chmod 666 /dev/kvm; cd work
  OUT=$box/out timeout 2700 bash step.sh > $box/out/log.txt 2>&1; code=$?; echo $code > $box/out/result; exit $code ;;
give)
  [ -d out ] || exit 0
  tar czf out.tgz out; openssl cms -encrypt -binary -aes-256-cbc -outform DER -in out.tgz -out out.box $home/me.pem
  # GitHub takes no file over 100 MB.
  rm -f part-*; split -b 45m out.box part-; echo "$GITHUB_SHA" > for.txt; put android-out part-* for.txt ;;
esac
