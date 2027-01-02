#!/bin/sh
#
# collect-sources.sh - gather the source of every GPL or LGPL package in the images
#
# Usage: collect-sources.sh <output directory> <package list>...
#
# Each package list is a packages-<fs>.txt file that build.sh writes beside an image: one
# tab-separated line per package with its name, version, origin, flavor, licence logic, licences,
# and ports_top_git_hash (the FreeBSD ports commit a ports package was built from).
#
# The script gathers the source of every package whose licences include a GPL, LGPL, or AGPL
# licence, dual-licensed packages included.
#
# A base system package (origin base/...) is built from FreeBSD's src repository. Its version names
# the release and patch level (15.1 is the tag release/15.1.0, 15.1p3 is release/15.1.0-p3), and
# base_src_dirs below names the src directories it is built from, with share/mk, the build
# framework. A GPL base package that base_src_dirs does not know, or a version that names no tag,
# stops the script, so a new one is mapped before an image ships without its source.
#
# For a ports package, the script takes the ports tree at that commit and keeps the port's directories (its
# Makefile, distinfo, and patches, with any master port or included Makefile directory) and the
# ports framework (Mk, Keywords, Templates), and downloads every distfile the port's distinfo
# names. FreeBSD's distfile cache serves files over plain HTTP only (its HTTPS certificate names
# pkg.freebsd.org), so each file must match the SHA256 and SIZE that distinfo gives; distinfo itself
# comes from the ports repository over HTTPS.
#
# Writes to the output directory:
#   freebsd-image-source.tar  a freebsd-image-source/ folder holding SOURCES.txt (which files belong
#                             to which package), the package lists, distfiles/,
#                             ports/<commit>/ for each ports commit, and src/<tag>/ for each
#                             FreeBSD release tag
#   packages-<fs>.txt         copies of the package lists
#   SHA256SUMS                checksums of the files above
#
# Environment: PORTS_REPOSITORY (default https://github.com/freebsd/freebsd-ports.git) and
# SRC_REPOSITORY (default https://github.com/freebsd/freebsd-src.git), the FreeBSD Project's
# mirrors, and DISTFILE_SITE (default http://distcache.FreeBSD.org/ports-distfiles).
#
# Needs git, curl, GNU tar, and sha256sum (the GitHub runner).

set -eu

PORTS_REPOSITORY=${PORTS_REPOSITORY:-https://github.com/freebsd/freebsd-ports.git}
SRC_REPOSITORY=${SRC_REPOSITORY:-https://github.com/freebsd/freebsd-src.git}
DISTFILE_SITE=${DISTFILE_SITE:-http://distcache.FreeBSD.org/ports-distfiles}
ARCHIVE_NAME="freebsd-image-source"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

usage() {
    echo "Usage: $(basename "$0") <output directory> <package list>..." >&2
    exit 64
}

[ "$#" -ge 2 ] || usage
out_dir=$1
shift

for tool in git curl tar sha256sum; do
    command -v "${tool}" >/dev/null 2>&1 || fail "${tool} is not installed"
done

work=$(mktemp -d)
trap 'rm -rf "${work}"' EXIT
stage="${work}/${ARCHIVE_NAME}"
mkdir -p "${stage}/distfiles" "${stage}/ports" "${stage}/src" "${stage}/lists" "${out_dir}"

# base_src_dirs() - print the src directories a GPL base system package is built from
#
# Inputs: $1 = package name without "FreeBSD-" and without a -dbg, -dev, -lib32, or -man suffix
#
# Outputs: Prints the directories, space separated (read from each directory's Makefile at the
#          release tag); returns 1 for a package with no entry.
#
base_src_dirs() {
    case "$1" in
        # gnu/usr.bin/diff3/Makefile: PACKAGE= diff3, sources from contrib/diff
        diff3) echo "gnu/usr.bin/diff3 contrib/diff share/mk" ;;
        *) return 1 ;;
    esac
}

# release_tag() - print the src tag a base package version was built from
#
# Inputs: $1 = base package version, such as 15.1 or 15.1p3
#
release_tag() {
    printf '%s\n' "$1" | sed -n 's/^\([0-9][0-9]*\.[0-9][0-9]*\)$/release\/\1.0/p; s/^\([0-9][0-9]*\.[0-9][0-9]*\)p\([0-9][0-9]*\)$/release\/\1.0-p\2/p'
}

# normalize_path() - print a relative path with "." and ".." segments resolved
#
# Inputs: $1 = path relative to the top of the ports tree, such as devel/gettext-runtime/../gettext
#
# Outputs: Prints the resolved path; returns 1 if it would leave the ports tree.
#
normalize_path() {
    printf '%s\n' "$1" | awk -F / '{
        n = 0
        for (i = 1; i <= NF; i++) {
            if ($i == "" || $i == ".") continue
            if ($i == "..") { if (n == 0) exit 1; n--; continue }
            part[++n] = $i
        }
        if (n == 0) exit 1
        path = part[1]
        for (i = 2; i <= n; i++) path = path "/" part[i]
        print path
    }'
}

# port_file() - print a file of the ports tree at a commit
#
# Inputs: $1 = commit, $2 = path
#
port_file() {
    git -C "${work}/ports" show "$1:$2"
}

# --- 1. Select the GPL and LGPL packages from the lists -------------------------------------------

for list in "$@"; do
    [ -s "${list}" ] || fail "${list} is missing or empty"
    name=$(basename "${list}")
    [ ! -e "${stage}/lists/${name}" ] || fail "two package lists are named ${name}"
    cp "${list}" "${stage}/lists/${name}"
    cp "${list}" "${out_dir}/${name}"
done

if ! awk -F '\t' '
    /^#/ || NF == 0 { next }
    NF != 7 { printf "ERROR: %s line %d has %d fields, not 7\n", FILENAME, FNR, NF > "/dev/stderr"; bad = 1; next }
    $6 ~ /GPL/ { print $7 "\t" $3 "\t" $1 "\t" $2 "\t" $6 }
    END { exit bad }
' "$@" >"${work}/selected.raw"; then
    fail "a package list is malformed"
fi
[ -s "${work}/selected.raw" ] || fail "no package in the lists has a GPL or LGPL licence; a list is probably incomplete"
# Base system packages (origin base/...) come from src; every other package from ports.
awk -F '\t' '$2 ~ /^base\//' "${work}/selected.raw" | sort -u >"${work}/selected.base"
awk -F '\t' '$2 !~ /^base\//' "${work}/selected.raw" | sort -u >"${work}/selected"
echo ">>> GPL and LGPL packages:"
cut -f 3,4,5 "${work}/selected" "${work}/selected.base" | sed 's/^/    /'
if cut -f 1 "${work}/selected" | grep -Evqx '[0-9a-f]{40}'; then
    fail "a GPL or LGPL ports package has no ports_top_git_hash, so its ports commit is unknown: $(grep -Ev '^[0-9a-f]{40}	' "${work}/selected" | cut -f 3 | tr '\n' ' ')"
fi

# --- 2. Base system packages: their src directories at the release tag of their version --------

git init -q "${work}/src"
git -C "${work}/src" remote add origin "${SRC_REPOSITORY}"
: >"${work}/src-rows"
while IFS="$(printf '\t')" read -r _ origin name version licences; do
    key=${name#FreeBSD-}
    for suffix in -dbg-lib32 -lib32 -dbg -dev -man; do
        key=${key%"${suffix}"}
    done
    dirs=$(base_src_dirs "${key}") ||
        fail "${name} (${licences}) is a GPL base package with no entry in base_src_dirs; add the src directories it is built from"
    tag=$(release_tag "${version}")
    [ -n "${tag}" ] || fail "${name} version ${version} names no FreeBSD release tag"
    printf '%s\t%s\t%s\t%s\t%s\n' "${name}" "${version}" "${licences}" "${tag}" "${dirs}" >>"${work}/src-rows"
done <"${work}/selected.base"

cut -f 4 "${work}/src-rows" | sort -u >"${work}/tags"
while read -r tag; do
    echo ">>> Fetching src tag ${tag}"
    git -C "${work}/src" fetch -q --depth 1 --filter=blob:none origin "refs/tags/${tag}:refs/tags/${tag}" ||
        fail "unable to fetch src tag ${tag} from ${SRC_REPOSITORY}"
    tag_dir="${stage}/src/$(printf '%s' "${tag}" | tr '/' '-')"
    awk -F '\t' -v t="${tag}" '$4 == t { n = split($5, d, " "); for (i = 1; i <= n; i++) print d[i] }' \
        "${work}/src-rows" | sort -u >"${work}/src-dirs"
    # shellcheck disable=SC2046 # one argument per directory; src directories hold no spaces
    git -C "${work}/src" archive --format=tar -o "${work}/src.tar" "${tag}" $(cat "${work}/src-dirs") ||
        fail "unable to archive src tag ${tag}"
    mkdir -p "${tag_dir}"
    tar -xf "${work}/src.tar" -C "${tag_dir}"
    rm -f "${work}/src.tar"
done <"${work}/tags"

# --- 3. Fetch each ports commit, trees only; files are read on demand ----------------------------

git init -q "${work}/ports"
git -C "${work}/ports" remote add origin "${PORTS_REPOSITORY}"
cut -f 1 "${work}/selected" | sort -u >"${work}/commits"
while read -r commit; do
    echo ">>> Fetching ports commit ${commit}"
    git -C "${work}/ports" fetch -q --depth 1 --filter=blob:none origin "${commit}" ||
        fail "unable to fetch ports commit ${commit} from ${PORTS_REPOSITORY}"
done <"${work}/commits"

# --- 4. Resolve each port's directories and distinfo, and download its distfiles -----------------

{
    echo "# The source of each GPL or LGPL package in the FreeBSD cloud images built from"
    echo "# https://github.com/cdf-eagles/freebsd-cloud-img. Ports packages: the port directories"
    echo "# under ports/<commit>/ (Makefile, distinfo, patches) with the ports framework of that"
    echo "# commit, and the upstream distfiles under distfiles/; to build one, copy ports/<commit>"
    echo "# to a FreeBSD ports tree and run make in the port's directory with DISTDIR set to"
    echo "# distfiles/. Base system packages: their directories of FreeBSD's src repository under"
    echo "# src/<tag>/, with share/mk. lists/ holds each image's package list."
    printf '# package\tversion\tlicences\tports commit or src tag\tdirectories\tdistfiles\n'
    awk -F '\t' -v OFS='\t' '{ print $1, $2, $3, $4, $5, "-" }' "${work}/src-rows"
} >"${stage}/SOURCES.txt"

while IFS="$(printf '\t')" read -r commit origin name version licences; do
    port_file "${commit}" "${origin}/Makefile" >"${work}/Makefile" ||
        fail "${origin}/Makefile is not in ports commit ${commit}"

    # Directories whose Makefiles the port includes with "${.CURDIR}/..." belong to its build.
    echo "${origin}" >"${work}/pdirs"
    echo "${origin}/Makefile" >"${work}/makefiles"
    sed -n 's|^\.include[[:space:]]*"[$]{\.CURDIR}/\([^"]*\)".*|\1|p' "${work}/Makefile" >"${work}/includes"
    while read -r inc; do
        inc_path=$(normalize_path "${origin}/${inc}") || fail "${origin} includes ${inc}, outside the ports tree"
        echo "${inc_path%/*}" >>"${work}/pdirs"
        echo "${inc_path}" >>"${work}/makefiles"
    done <"${work}/includes"

    # distinfo is in the port's own directory, or where DISTINFO_FILE or MASTERDIR points.
    distinfo=""
    if git -C "${work}/ports" cat-file -e "${commit}:${origin}/distinfo" 2>/dev/null; then
        distinfo="${origin}/distinfo"
    else
        while read -r mk; do
            port_file "${commit}" "${mk}" >"${work}/mk" || fail "${mk} is not in ports commit ${commit}"
            target=$(sed -n 's|^DISTINFO_FILE[?:]*=[[:space:]]*[$]{\.CURDIR}/\([^[:space:]]*\).*|\1|p' "${work}/mk" | head -n 1)
            if [ -n "${target}" ]; then
                distinfo=$(normalize_path "${origin}/${target}") || fail "${mk}: DISTINFO_FILE leaves the ports tree"
                break
            fi
            target=$(sed -n 's|^MASTERDIR[?:]*=[[:space:]]*[$]{\.CURDIR}/\([^[:space:]]*\).*|\1|p' "${work}/mk" | head -n 1)
            if [ -n "${target}" ]; then
                master=$(normalize_path "${origin}/${target}") || fail "${mk}: MASTERDIR leaves the ports tree"
                echo "${master}" >>"${work}/pdirs"
                distinfo="${master}/distinfo"
                break
            fi
        done <"${work}/makefiles"
    fi
    [ -n "${distinfo}" ] || fail "no distinfo found for ${origin} at ports commit ${commit}"
    echo "${distinfo%/*}" >>"${work}/pdirs"
    cat "${work}/pdirs" >>"${work}/dirs.${commit}"

    port_file "${commit}" "${distinfo}" >"${work}/distinfo" ||
        fail "${distinfo} is not in ports commit ${commit}"
    if ! awk '
        /^SHA256 \(/ { f = $0; sub(/^SHA256 \(/, "", f); sub(/\) = [0-9a-f]+$/, "", f); sha[f] = $NF; order[++n] = f; next }
        /^SIZE \(/ { f = $0; sub(/^SIZE \(/, "", f); sub(/\) = [0-9]+$/, "", f); size[f] = $NF; next }
        END {
            if (n == 0) exit 1
            for (i = 1; i <= n; i++) {
                f = order[i]
                if (size[f] == "" || f ~ /(^|\/)\.\.(\/|$)/ || f ~ /^\//) exit 1
                print f "\t" sha[f] "\t" size[f]
            }
        }
    ' "${work}/distinfo" >"${work}/files"; then
        fail "${distinfo} at ports commit ${commit} has no usable SHA256 and SIZE lines"
    fi

    files=""
    while IFS="$(printf '\t')" read -r file sha size; do
        files="${files}${files:+,}${file}"
        dest="${stage}/distfiles/${file}"
        if [ -f "${dest}" ] && [ "$(wc -c <"${dest}" | tr -d ' ')" = "${size}" ] &&
            [ "$(sha256sum "${dest}" | cut -d ' ' -f 1)" = "${sha}" ]; then
            continue
        fi
        echo ">>> Downloading ${file} (${size} bytes) for ${name}"
        mkdir -p "$(dirname "${dest}")"
        curl -fsSL --retry 5 --retry-delay 10 --retry-all-errors --connect-timeout 30 --max-time 1800 \
            -o "${dest}.part" "${DISTFILE_SITE}/${file}" || fail "unable to download ${DISTFILE_SITE}/${file}"
        got_size=$(wc -c <"${dest}.part" | tr -d ' ')
        [ "${got_size}" = "${size}" ] || fail "${file} is ${got_size} bytes; ${distinfo} says ${size}"
        got_sha=$(sha256sum "${dest}.part" | cut -d ' ' -f 1)
        [ "${got_sha}" = "${sha}" ] || fail "${file} has SHA256 ${got_sha}; ${distinfo} says ${sha}"
        mv "${dest}.part" "${dest}"
    done <"${work}/files"

    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "${name}" "${version}" "${licences}" "${commit}" \
        "$(sort -u "${work}/pdirs" | tr '\n' ' ' | sed 's/ $//')" "${files}" >>"${stage}/SOURCES.txt"
done <"${work}/selected"

# --- 5. Keep the port directories and the ports framework of each commit -------------------------

while read -r commit; do
    sort -u "${work}/dirs.${commit}" >"${work}/dirs"
    # shellcheck disable=SC2046 # one argument per directory; port directories hold no spaces
    git -C "${work}/ports" archive --format=tar -o "${work}/ports.tar" "${commit}" \
        Mk Keywords Templates $(cat "${work}/dirs") || fail "unable to archive ports commit ${commit}"
    mkdir -p "${stage}/ports/${commit}"
    tar -xf "${work}/ports.tar" -C "${stage}/ports/${commit}"
    rm -f "${work}/ports.tar"
done <"${work}/commits"

# --- 6. Write the archive and the checksums ------------------------------------------------------

tar --sort=name --owner=0 --group=0 --numeric-owner -cf "${out_dir}/${ARCHIVE_NAME}.tar" \
    -C "${work}" "${ARCHIVE_NAME}"
(
    cd "${out_dir}"
    sha256sum -- "${ARCHIVE_NAME}.tar" packages-*.txt >SHA256SUMS
)
echo ">>> ${out_dir}/${ARCHIVE_NAME}.tar: $(wc -c <"${out_dir}/${ARCHIVE_NAME}.tar" | tr -d ' ') bytes,"\
    "$(find "${stage}/distfiles" -type f | wc -l | tr -d ' ') distfiles, $(wc -l <"${work}/commits" | tr -d ' ') ports commits,"\
    "$(wc -l <"${work}/tags" | tr -d ' ') src tags"
cat "${out_dir}/SHA256SUMS"
