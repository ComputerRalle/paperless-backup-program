// Embed the Linux launcher and worker so an EXE can deploy them without local script files.
// Linux-Starter und Backupskript einbetten, damit die EXE sie ohne lokale Skriptdateien bereitstellt.
function ServerBackupLaunchScript: string;
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.Add('set -eu');
    Lines.Add('umask 077');
    Lines.Add('stage=' + ShMsg('script.msg.checkDocker'));
    Lines.Add('build_dir=');
    Lines.Add('finish_launch() {');
    Lines.Add('  rc=$?');
    Lines.Add('  trap - EXIT');
    Lines.Add('  if [ -n "$build_dir" ]; then rm -f -- "$build_dir/Dockerfile" "$build_dir/worker.sh"; rmdir -- "$build_dir" || :; fi');
    Lines.Add('  if [ "$rc" -ne 0 ]; then printf ''ERROR: %s\n'' ' + ShMsg('script.msg.exitCodeDot', ['$stage', '$rc']) + '; fi');
    Lines.Add('  exit 0');
    Lines.Add('}');
    Lines.Add('trap finish_launch EXIT');
    Lines.Add('trap ''exit 1'' HUP INT TERM');
    Lines.Add('');
    // Keep Docker discovery, bind paths and the worker on the same local daemon.
    // Docker-Ermittlung, Bind-Pfade und Backupcontainer auf demselben lokalen Daemon halten.
    Lines.Add('socket=/var/run/docker.sock');
    Lines.Add('[ -S "$socket" ]');
    Lines.Add('case "${DOCKER_HOST:-unix://$socket}" in "unix://$socket") ;; *) exit 1;; esac');
    Lines.Add('[ "$(docker context inspect --format ''{{.Endpoints.docker.Host}}'' 2>/dev/null)" = "unix://$socket" ]');
    Lines.Add('docker info >/dev/null 2>&1');
    Lines.Add('profile=$(printf ''%s\n%s\n%s\n'' "$compose" "$project" "$target" | sha256sum)');
    Lines.Add('profile=${profile%% *}');
    Lines.Add('');
    // Use a fixed container name as a daemon-side lock and verify its ownership before reuse.
    // Einen festen Containernamen als Sperre verwenden und vor der Wiederverwendung das Label prüfen.
    // Also keep this version's launcher out of an active restore's mount and space checks.
    // Auch den Starter während einer Wiederherstellung von Mount- und Platzprüfungen fernhalten.
    Lines.Add('stage=' + ShMsg('script.msg.checkRunningRestore'));
    Lines.Add('restore=$(docker ps -q --filter "name=^/paperless-pg18-restore-job$" --filter "label=de.computerralle.paperless.restore=pg18")');
    Lines.Add('if [ -n "$restore" ]; then stage=' + ShMsg('script.msg.restoreAlreadyRunning') + '; exit 1; fi');
    Lines.Add('');
    Lines.Add('stage=' + ShMsg('script.msg.checkExistingBackup'));
    Lines.Add('old=$(docker ps -aq --no-trunc --filter "name=^/$job$" 2>/dev/null)');
    Lines.Add('if [ -n "$old" ]; then');
    Lines.Add('  [ "$(docker inspect --format ''{{index .Config.Labels "de.computerralle.paperless.backup"}}'' "$old" 2>/dev/null)" = pg18 ]');
    Lines.Add('  old_status=$(docker inspect --format ''{{.State.Status}}'' "$old" 2>/dev/null)');
    Lines.Add('  case "$old_status" in');
    Lines.Add('    running|restarting|paused)');
    Lines.Add('      [ "$(docker inspect --format ''{{index .Config.Labels "de.computerralle.paperless.backup.profile"}}'' "$old")" = "$profile" ] ||');
    Lines.Add('        { stage=' + ShMsg('script.msg.otherBackupRunning') + '; exit 1; }');
    Lines.Add('      printf ''OK: %s\n'' "$old"; exit 0;;');
    Lines.Add('    created|exited|dead) ;;');
    Lines.Add('    *) exit 1;;');
    Lines.Add('  esac');
    Lines.Add('fi');
    Lines.Add('');
    Lines.Add('stage=' + ShMsg('script.msg.findContainers'));
    Lines.Add('compose_dir=${compose%/*}');
    Lines.Add('[ -n "$compose_dir" ] || compose_dir=/');
    Lines.Add('cd -- "$compose_dir"');
    Lines.Add('[ -r "$compose" ]');
    Lines.Add('compose_cmd() {');
    Lines.Add('  if [ -n "$project" ]; then docker compose -f "$compose" -p "$project" "$@"');
    Lines.Add('  else docker compose -f "$compose" "$@"; fi');
    Lines.Add('}');
    Lines.Add('web=$(compose_cmd ps -q paperless 2>/dev/null)');
    Lines.Add('db=$(compose_cmd ps -q db 2>/dev/null)');
    Lines.Add('case "$web" in ''''|*[!a-f0-9]*) exit 1;; esac');
    Lines.Add('case "$db" in ''''|*[!a-f0-9]*) exit 1;; esac');
    Lines.Add('[ "$web" != "$db" ]');
    Lines.Add('version=$(docker exec "$db" postgres --version 2>/dev/null)');
    Lines.Add('case "$version" in ''postgres (PostgreSQL) 18.''*) ;; *) stage=' + ShMsg('script.msg.postgres18Check') + '; exit 1;; esac');
    Lines.Add('broker=$(compose_cmd ps -q broker 2>/dev/null || :)');
    Lines.Add('gotenberg=$(compose_cmd ps -q gotenberg 2>/dev/null || :)');
    Lines.Add('tika=$(compose_cmd ps -q tika 2>/dev/null || :)');
    Lines.Add('');
    // Resolve the host paths from the running containers before creating the worker's bind mounts.
    // Vor dem Einbinden in den Backupcontainer die Hostpfade aus den laufenden Containern ermitteln.
    Lines.Add('mount_source() {');
    Lines.Add('  source=$(docker inspect --format "{{range .Mounts}}{{if eq .Destination \"$2\"}}{{println .Source}}{{end}}{{end}}" "$1" 2>/dev/null) || return 1');
    Lines.Add('  case "$source" in /*) ;; *) return 1;; esac');
    Lines.Add('  case "$source" in *,*|*\"*|*''');
    Lines.Add('''*) return 1;; esac');
    Lines.Add('  realpath -e -- "$source"');
    Lines.Add('}');
    Lines.Add('');
    Lines.Add('stage=' + ShMsg('script.msg.findSources'));
    Lines.Add('data=$(mount_source "$web" /usr/src/paperless/data)');
    Lines.Add('media=$(mount_source "$web" /usr/src/paperless/media)');
    Lines.Add('export_dir=$(mount_source "$web" /usr/src/paperless/export)');
    Lines.Add('dbdata=$(mount_source "$db" /var/lib/postgresql)');
    Lines.Add('for source in "$data" "$media" "$export_dir" "$dbdata"; do');
    Lines.Add('  [ "$source" != / ] && [ -d "$source" ] && [ -r "$source" ]');
    Lines.Add('done');
    // An export below /mnt must be backed by an active mount, not a fallback directory on root.
    // Exportpfade unter /mnt muessen aktiv eingehaengt sein, damit kein leerer Ersatzordner gesichert wird.
    Lines.Add('case "$export_dir" in');
    Lines.Add('  /mnt/*)');
    Lines.Add('    stage=' + ShMsg('script.msg.checkExportMount'));
    Lines.Add('    export_mount=$(findmnt -n -o TARGET --target "$export_dir")');
    Lines.Add('    case "$export_mount" in /mnt|/mnt/*) ;; *) exit 1;; esac');
    Lines.Add('    ;;');
    Lines.Add('esac');
    Lines.Add('');
    Lines.Add('stage=' + ShMsg('script.msg.checkTargetSpace'));
    Lines.Add('target=$(realpath -e -- "$target")');
    Lines.Add('case "$target" in /|*,*|*\"*|*''');
    Lines.Add('''*) exit 1;; esac');
    Lines.Add('[ -d "$target" ] && [ -w "$target" ]');
    Lines.Add('total=0');
    Lines.Add('db_size=0');
    Lines.Add('stage=' + ShMsg('script.msg.checkFileTypes'));
    Lines.Add('for source in "$data" "$media" "$export_dir"; do');
    Lines.Add('  unfinished=$(find "$source" -mindepth 1 -maxdepth 1 -name ''.paperless-restore-*'' -print -quit)');
    Lines.Add('  [ -z "$unfinished" ] || { stage=' + ShMsg('script.msg.checkOldWorkDir') + '; exit 1; }');
    Lines.Add('  unsupported=$(find "$source" -mindepth 1 ! -type f ! -type d -print -quit)');
    Lines.Add('  [ -z "$unsupported" ] || { stage=' + ShMsg('script.msg.sourceHasLink') + '; exit 1; }');
    Lines.Add('done');
    Lines.Add('stage=' + ShMsg('script.msg.checkTargetSpace'));
    Lines.Add('for source in "$data" "$media" "$export_dir" "$dbdata"; do');
    Lines.Add('  case "$target/" in "$source/"*) exit 1;; esac');
    Lines.Add('  case "$source/" in "$target/"*) exit 1;; esac');
    Lines.Add('  measure=$(du -sbl -- "$source")');
    Lines.Add('  bytes=${measure%%[!0-9]*}');
    Lines.Add('  case "$bytes" in ''''|*[!0-9]*) exit 1;; esac');
    Lines.Add('  total=$((total + bytes))');
    Lines.Add('  if [ "$source" = "$dbdata" ]; then db_size=$bytes; fi');
    Lines.Add('done');
    Lines.Add('space=$(df -B1 --output=avail -- "$target" | awk ''NR == 2 { print $1 }'')');
    Lines.Add('case "$space" in ''''|*[!0-9]*) exit 1;; esac');
    // Budget for the uncompressed sources, a separate database dump and a safety reserve.
    // Platz für die unkomprimierten Quelldaten, den zusätzlichen Datenbankdump und eine Reserve einplanen.
    Lines.Add('required=$((total + db_size + total / 10 + 1073741824))');
    Lines.Add('if [ "$space" -lt "$required" ]; then');
    Lines.Add('  stage=' + ShMsg('script.msg.spaceNeeded', ['$space', '$required']));
    Lines.Add('  exit 1');
    Lines.Add('fi');
    Lines.Add('');
    // Build the controlled worker image before stopping any application service.
    // Das eigene Backupimage bauen, bevor ein Anwendungsdienst gestoppt wird.
    Lines.Add('stage=' + ShMsg('script.msg.prepareBackupImage'));
    Lines.Add('build_dir=$(mktemp -d)');
    Lines.Add('cat > "$build_dir/Dockerfile" <<''PAPERLESS_DOCKERFILE''');
    Lines.Add('FROM docker:cli');
    Lines.Add('RUN apk add --no-cache tar && (command -v flock >/dev/null || apk add --no-cache flock)');
    Lines.Add('COPY worker.sh /paperless-backup.sh');
    Lines.Add('RUN ["/bin/sh", "-n", "/paperless-backup.sh"]');
    Lines.Add('ENTRYPOINT ["/bin/sh", "/paperless-backup.sh"]');
    Lines.Add('PAPERLESS_DOCKERFILE');
    Lines.Add('cat > "$build_dir/worker.sh" <<''PAPERLESS_WORKER''');
    Lines.Add('#!/bin/sh');
    Lines.Add('set -eu');
    Lines.Add('umask 077');
    Lines.Add('stage=' + ShMsg('script.msg.prepareBackup'));
    // Hold the shared Docker-volume lock until backup cleanup has restarted the services.
    // Die gemeinsame Docker-Volume-Sperre bis zum Dienstneustart beim Aufräumen halten.
    Lines.Add('exec 9>>/operation-lock/job.lock');
    Lines.Add('if ! flock -n 9; then printf ''%s\n'' ' + ShText(TrFmt('script.msg.prefix.error', [Tr('script.msg.workerBusy')])) + '; exit 1; fi');
    Lines.Add('restart_db=0');
    Lines.Add('restart_web=0');
    Lines.Add('archive_progress_pid=');
    Lines.Add('');
    // Monitor archive size without inheriting the operation lock.
    // Die Archivgröße anzeigen, ohne die Sperre an den Beobachter zu vererben.
    // Read the compressed archive size while tar writes it. Stop the observer before resuming services.
    // Beim Schreiben mit tar die komprimierte Archivgröße ermitteln. Den Beobachter vor dem Dienstneustart beenden.
    Lines.Add('archive_progress() {');
    Lines.Add('  trap - EXIT');
    Lines.Add('  timer=');
    Lines.Add('  trap ''if [ -n "$timer" ]; then kill "$timer" 2>/dev/null || :; wait "$timer" 2>/dev/null || :; fi; exit 0'' HUP INT TERM');
    Lines.Add('  last_mib=0');
    Lines.Add('  while :; do');
    Lines.Add('    sleep 8 &');
    Lines.Add('    timer=$!');
    Lines.Add('    wait "$timer" || return');
    Lines.Add('    timer=');
    Lines.Add('    bytes=$(stat -c %s -- "$1" 2>/dev/null) || continue');
    Lines.Add('    case "$bytes" in ''''|*[!0-9]*) continue;; esac');
    Lines.Add('    mib=$((bytes / 1048576))');
    Lines.Add('    if [ "$mib" -gt "$last_mib" ]; then');
    Lines.Add('      printf ''%s\n'' ' + ShMsg('script.msg.archiveWritten', ['$2', '$mib']));
    Lines.Add('      last_mib=$mib');
    Lines.Add('    fi');
    Lines.Add('  done');
    Lines.Add('}');
    Lines.Add('stop_archive_progress() {');
    Lines.Add('  if [ -n "$archive_progress_pid" ]; then');
    Lines.Add('    kill "$archive_progress_pid" 2>/dev/null || :');
    Lines.Add('    wait "$archive_progress_pid" 2>/dev/null || :');
    Lines.Add('    archive_progress_pid=');
    Lines.Add('  fi');
    Lines.Add('}');
    Lines.Add('');
    // Restore services stopped by this run, even when an archive fails.
    // Die in diesem Lauf gestoppten Dienste auch bei Archivfehlern starten.
    AddServerPaperlessReadyCheck(Lines);
    Lines.Add('resume_services() {');
    Lines.Add('  if [ "$restart_db" -eq 1 ]; then');
    Lines.Add('    docker start "$db" >/dev/null 2>&1 || return 1');
    Lines.Add('    tries=0');
    Lines.Add('    until docker exec "$db" sh -c ''pg_isready -q -U "${POSTGRES_USER:-paperless}" -d "${POSTGRES_DB:-paperless}"'' >/dev/null 2>&1; do');
    Lines.Add('      tries=$((tries + 1))');
    Lines.Add('      [ "$tries" -lt 60 ] || return 1');
    Lines.Add('      sleep 2');
    Lines.Add('    done');
    Lines.Add('    restart_db=0');
    Lines.Add('  fi');
    Lines.Add('  if [ "$restart_web" -eq 1 ]; then');
    Lines.Add('    docker start "$web" >/dev/null 2>&1 || return 1');
    Lines.Add('    wait_paperless "$web" || return 1');
    Lines.Add('    restart_web=0');
    Lines.Add('  fi');
    Lines.Add('}');
    Lines.Add('');
    Lines.Add('finish() {');
    Lines.Add('  rc=$?');
    Lines.Add('  trap - EXIT');
    Lines.Add('  trap '''' HUP INT TERM');
    Lines.Add('  stop_archive_progress');
    Lines.Add('  if ! resume_services; then');
    Lines.Add('    printf ''%s\n'' ' + ShText(TrFmt('script.msg.prefix.error', [Tr('script.msg.servicesNotRestarted')])));
    Lines.Add('    rc=1');
    Lines.Add('  fi');
    Lines.Add('  if [ "$rc" -ne 0 ]; then');
    Lines.Add('    message=' + ShMsg('script.msg.incompleteFiles', ['$stage', '$partial']));
    Lines.Add('    printf ''%s\n'' ' + ShMsg('script.msg.prefix.error', ['$message']));
    Lines.Add('  fi');
    Lines.Add('  exit "$rc"');
    Lines.Add('}');
    Lines.Add('');
    Lines.Add('web=$1');
    Lines.Add('db=$2');
    Lines.Add('run=$3');
    Lines.Add('prefix=$4');
    Lines.Add('broker=$5');
    Lines.Add('gotenberg=$6');
    Lines.Add('tika=$7');
    Lines.Add('host_target=$8');
    Lines.Add('required=$9');
    Lines.Add('stamp=${10}');
    // Keep unfinished backups outside the timestamp naming scheme used by listing and download.
    // Unfertige Sicherungen vom Zeitstempelformat für Auflistung und Download fernhalten.
    Lines.Add('partial="/backup/.paperless-$run.partial"');
    Lines.Add('final="/backup/$stamp"');
    Lines.Add('trap finish EXIT');
    Lines.Add('trap ''exit 1'' HUP INT TERM');
    Lines.Add('stage=' + ShMsg('script.msg.recheckSpace'));
    Lines.Add('free_kib=$(df -Pk /backup | awk ''NR == 2 { print $4 }'')');
    Lines.Add('case "$free_kib" in ''''|*[!0-9]*) exit 1;; esac');
    Lines.Add('[ "$free_kib" -ge $(((required + 1023) / 1024)) ]');
    Lines.Add('[ ! -e "$final" ] && [ ! -L "$final" ]');
    Lines.Add('mkdir -- "$partial"');
    Lines.Add('[ "$(docker inspect --format ''{{.State.Running}}'' "$web" 2>/dev/null)" = true ]');
    Lines.Add('[ "$(docker inspect --format ''{{.State.Running}}'' "$db" 2>/dev/null)" = true ]');
    Lines.Add('printf ''%s\n'' ' + ShMsg('script.msg.backupStarted', ['$run']));
    Lines.Add('');
    // Capture metadata before stopping Paperless; never send the key to the log.
    // Metadaten vor dem Stopp sichern und den Schlüssel aus dem Log heraushalten.
    Lines.Add('stage=' + ShMsg('script.msg.saveKey'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('key=$(docker exec "$web" sh -c ''');
    Lines.Add('  if [ -n "${PAPERLESS_SECRET_KEY:-}" ]; then printf "%s" "$PAPERLESS_SECRET_KEY"');
    Lines.Add('  elif [ -n "${PAPERLESS_SECRET_KEY_FILE:-}" ]; then cat -- "$PAPERLESS_SECRET_KEY_FILE"');
    Lines.Add('  else exit 1; fi'' 2>/dev/null)');
    Lines.Add('case "$key" in ''''|*''');
    Lines.Add('''*) exit 1;; esac');
    Lines.Add('printf ''PAPERLESS_SECRET_KEY=%s\n'' "$key" > "$partial/paperless_secret_key.txt"');
    Lines.Add('unset key');
    Lines.Add('stage=' + ShMsg('script.msg.saveVersions'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('image_version() {');
    Lines.Add('  if [ -z "$1" ]; then printf ''%s'' ' + ShMsg('script.msg.unknown') + '; return; fi');
    Lines.Add('  ref=$(docker inspect --format ''{{.Config.Image}}'' "$1" 2>/dev/null) || return 1');
    Lines.Add('  case "${ref##*/}" in');
    Lines.Add('    *@*) printf ''%s'' "${ref##*@}";;');
    Lines.Add('    *:*) printf ''%s'' "${ref##*:}";;');
    Lines.Add('    *) printf ''%s'' latest;;');
    Lines.Add('  esac');
    Lines.Add('}');
    Lines.Add('{');
    Lines.Add('  printf ''%s\n'' ' + ShMsg('script.msg.versionsTitle') + ' ''---------------------------------------------------------''');
    Lines.Add('  printf ''Paperless-Version: %s\n'' "$(image_version "$web")"');
    Lines.Add('  printf ''Postgres-Version: %s\n'' "$(image_version "$db")"');
    Lines.Add('  printf ''Valkey-Version: %s\n'' "$(image_version "$broker")"');
    Lines.Add('  printf ''Gotenberg-Version: %s\n'' "$(image_version "$gotenberg")"');
    Lines.Add('  printf ''Tika-Version: %s\n'' "$(image_version "$tika")"');
    Lines.Add('  printf ''Alpine-Version: %s\nBusybox-Version: %s\n\n'' "$(image_version '''')" "$(image_version '''')"');
    Lines.Add('  printf ''%s\n'' ' + ShMsg('script.msg.versionsCreated', ['$stamp']));
    Lines.Add('} > "$partial/image_versionen.txt"');
    Lines.Add('if [ -f /source-mail.enc ]; then cp -- /source-mail.enc "$partial/email-versand.env.enc"; fi');
    Lines.Add('');
    // Stop application writers before the logical dump and stop PostgreSQL before its physical archive.
    // Paperless vor dem SQL-Dump und PostgreSQL vor dem physischen Archiv stoppen.
    Lines.Add('stage=' + ShMsg('script.msg.stopPaperless'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('restart_web=1');
    Lines.Add('docker stop -t 90 "$web" >/dev/null 2>&1');
    Lines.Add('web_state=$(docker inspect --format ''{{.State.Running}}:{{.State.ExitCode}}'' "$web" 2>/dev/null)');
    Lines.Add('case "$web_state" in false:137) exit 1;; false:*) ;; *) exit 1;; esac');
    Lines.Add('stage=' + ShMsg('script.msg.createSqlDump'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('dump="$partial/$prefix-db-1_backup.sql"');
    Lines.Add('docker exec "$db" sh -c ''');
    Lines.Add('  if [ -n "${POSTGRES_PASSWORD:-}" ]; then export PGPASSWORD="$POSTGRES_PASSWORD"');
    Lines.Add('  elif [ -n "${POSTGRES_PASSWORD_FILE:-}" ]; then PGPASSWORD=$(cat -- "$POSTGRES_PASSWORD_FILE") || exit 1; export PGPASSWORD; fi');
    Lines.Add('  exec pg_dump -w --encoding=UTF8 --no-owner --no-privileges -U "${POSTGRES_USER:-paperless}" -d "${POSTGRES_DB:-paperless}"');
    Lines.Add(''' > "$dump" 2>/dev/null');
    Lines.Add('[ -s "$dump" ]');
    Lines.Add('stage=' + ShMsg('script.msg.stopPostgres'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('restart_db=1');
    Lines.Add('docker stop -t 120 "$db" >/dev/null 2>&1');
    Lines.Add('[ "$(docker inspect --format ''{{.State.Running}}:{{.State.ExitCode}}'' "$db" 2>/dev/null)" = false:0 ]');
    Lines.Add('');
    Lines.Add('for role in data db_data_18 export media; do');
    Lines.Add('  stage=' + ShMsg('script.msg.writeArchive', ['$role']));
    Lines.Add('  printf ''%s\n'' "$stage"');
    Lines.Add('  archive="$partial/${prefix}_$role.tar.gz"');
    Lines.Add('  archive_progress "$archive" "$role" 9>&- &');
    Lines.Add('  archive_progress_pid=$!');
    Lines.Add('  if [ "$role" = db_data_18 ]; then');
    Lines.Add('    tar -czf "$archive" -C "/source-$role" . 2>/dev/null');
    Lines.Add('  else');
    Lines.Add('    stage=' + ShMsg('script.msg.checkVolumeTypes', ['$role']));
    Lines.Add('    unsupported=$(find "/source-$role" -mindepth 1 ! -type f ! -type d -print -quit)');
    Lines.Add('    if [ -n "$unsupported" ]; then stage=' + ShMsg('script.msg.volumeHasLink', ['$role']) + '; exit 1; fi');
    Lines.Add('    stage=' + ShMsg('script.msg.writeArchive', ['$role']));
    Lines.Add('    tar --hard-dereference -czf "$archive" -C "/source-$role" . 2>/dev/null');
    Lines.Add('  fi');
    Lines.Add('  stop_archive_progress');
    Lines.Add('done');
    Lines.Add('');
    // Bring Paperless back before validating the archives and publishing the completed directory.
    // Paperless vor der Archivprüfung und der Freigabe des fertigen Ordners wieder starten.
    Lines.Add('stage=' + ShMsg('script.msg.restartServices'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('resume_services');
    Lines.Add('stage=' + ShMsg('script.msg.checkArchives'));
    Lines.Add('printf ''%s\n'' "$stage"');
    Lines.Add('for role in data db_data_18 export media; do');
    Lines.Add('  tar -tzf "$partial/${prefix}_$role.tar.gz" >/dev/null 2>&1');
    Lines.Add('done');
    Lines.Add('stage=' + ShMsg('script.msg.publishBackup'));
    Lines.Add('printf ''%s\n'' "$stage"');
    // Publish only after service restart and archive validation, keeping any existing timestamp folder.
    // Erst nach Dienststart und Archivprüfung freigeben und vorhandene Zeitstempelordner erhalten.
    Lines.Add('mv -T -n -- "$partial" "$final"');
    Lines.Add('[ ! -e "$partial" ]');
    Lines.Add('printf ''%s\n'' ' + ShMsg('script.msg.backupDone', ['$host_target/$stamp']));
    Lines.Add('printf ''' + ServerBackupCompleteMarker + '%s\n'' "$host_target/$stamp"');
    Lines.Add('PAPERLESS_WORKER');
    Lines.Add('image_hash=$(sha256sum "$build_dir/worker.sh" "$build_dir/Dockerfile" | awk ''{print $1}'' | sha256sum)');
    Lines.Add('image="paperless-backup-pg18:${image_hash%% *}"');
    Lines.Add('if ! docker image inspect "$image" >/dev/null 2>&1; then');
    Lines.Add('  docker build -q -t "$image" "$build_dir" >/dev/null 2>&1');
    Lines.Add('fi');
    Lines.Add('');
    Lines.Add('stage=' + ShMsg('script.msg.startBackupContainer'));
    Lines.Add('if [ -n "$old" ]; then docker rm "$old" >/dev/null 2>&1; fi');
    Lines.Add('set -- --detach --name "$job" --restart=no --network none --stop-timeout 240 --log-driver local \');
    Lines.Add('  --label de.computerralle.paperless.backup=pg18 \');
    Lines.Add('  --label "de.computerralle.paperless.backup.profile=$profile" \');
    Lines.Add('  --label de.computerralle.paperless.maintenance=flock-v1 \');
    Lines.Add('  --mount type=volume,src=paperless-pg18-operation-lock,dst=/operation-lock \');
    Lines.Add('  --mount "type=bind,src=$socket,dst=/var/run/docker.sock" \');
    Lines.Add('  --mount "type=bind,src=$target,dst=/backup" \');
    Lines.Add('  --mount "type=bind,src=$data,dst=/source-data,readonly" \');
    Lines.Add('  --mount "type=bind,src=$media,dst=/source-media,readonly" \');
    Lines.Add('  --mount "type=bind,src=$export_dir,dst=/source-export,readonly" \');
    Lines.Add('  --mount "type=bind,src=$dbdata,dst=/source-db_data_18,readonly"');
    Lines.Add('mail="${compose_dir%/}/email-versand.env.enc"');
    Lines.Add('if [ -f "$mail" ]; then');
    Lines.Add('  case "$mail" in *,*|*\"*|*''');
    Lines.Add('''*) exit 1;; esac');
    Lines.Add('  set -- "$@" --mount "type=bind,src=$mail,dst=/source-mail.enc,readonly"');
    Lines.Add('fi');
    Lines.Add('stamp=$(date +%Y-%m-%d_%H-%M-%S)');
    Lines.Add('id=$(docker run "$@" "$image" "$web" "$db" "$run" "$prefix" "$broker" "$gotenberg" "$tika" "$target" "$required" "$stamp" 2>/dev/null)');
    Lines.Add('case "$id" in ''''|*[!a-f0-9]*) exit 1;; esac');
    Lines.Add('[ "${#id}" -eq 64 ]');
    Lines.Add('printf ''OK: %s\n'' "$id"');
    Result := StringReplace(Lines.Text, sLineBreak, #10, [rfReplaceAll]);
  finally
    Lines.Free;
  end;
end;
