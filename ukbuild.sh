#!/usr/bin/env bash
set -eE
SCRIPT_DIR="$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
SCRIPT_NAME="$( basename -- "${BASH_SOURCE[0]}" )"

# Generic Kernel Builder, Configurable.
# 2026 ubelstahl. Open-Source, Public Domain.
# Feel free to steal this script.
#
# Usage:
#     ./ukbuild help
#     ./ukbuild list
#     ./ukbuild create <name>

# ------------------------------------------------

# Configure kernel specific stuff here:
CLANG_DLURL="https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/heads/android11-release/clang-r383902.tar.gz"
UKBUILD_DIR="$SCRIPT_DIR/.ukbuild-files"
# ------------------------------------------------

# It would be better if you don't touch the rest.
# If you do, make sure to share it as your own version
# and state the modifications so other devs would understand.

OLDCURDIR="$PWD"
cd "$SCRIPT_DIR"
handle_error() {
    cd "$OLDCURDIR"
}

trap 'handle_error $LINENO' ERR
trap 'handle_error $LINENO' INT

CACHE_DIR="$UKBUILD_DIR/cache"
ARTIF_DIR="$UKBUILD_DIR/artifacts"

mkdir -p "$CACHE_DIR" || true
mkdir -p "$ARTIF_DIR" || true

VPATH="$PATH"
DISTRO_FAMILY=""

remove_path() {
    local target="$1"

    if [[ -z "$target" || "$target" == "/" || "$target" == "$HOME" ]]; then
        echo "Refusing unsafe path: '$target'" >&2
        exit 1
    fi

    if [[ ! -e "$target" && ! -L "$target" ]]; then
        return 0
    fi

    if git -C "$SCRIPT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        local rel_path="${target#"$SCRIPT_DIR"/}"
        if [[ -f "$target" ]] && git -C "$SCRIPT_DIR" ls-files --error-unmatch "$rel_path" >/dev/null 2>&1; then
            return 0
        fi
    fi

    rm -rf -- "$target"
}

mrproper() {
    exact_files=(
        ".ukbuild-files"
        "modules.order"
        "modules.builtin"
        "Module.symvers"
        "vmlinux"
        "vmlinux.cmd"
        ".vmlinux.cmd"
        ".version"
        "System.map"
        "arch/arm64/crypto/sha256-core.S"
        "arch/arm64/kernel/asm-offsets.s"
        "arch/arm64/kernel/vdso/vdso.lds"
        "arch/arm64/kernel/vdso/vdso.so"
        "arch/arm64/kernel/vdso/vdso.so.dbg"
        "arch/arm64/kernel/vmlinux.lds"
        "drivers/scsi/scsi_devinfo_tbl.c"
        "lib/crc32table.h"
        "lib/oid_registry_data.c"
        "net/wireless/shipped-certs.c"
        "security/selinux/av_permissions.h"
        "security/selinux/flask.h"
        "usr/initramfs_data.cpio"
        "usr/initramfs_data.cpio.d"
        "scripts/asn1_compiler"
        "scripts/bin2c"
        "scripts/extract-cert"
        "scripts/kallsyms"
        "scripts/sortextable"
        "scripts/basic/fixdep"
        "scripts/dtc/dtc"
        "scripts/genksyms/genksyms"
        "scripts/kconfig/conf"
        "scripts/mod/devicetable-offsets.h"
        "scripts/mod/devicetable-offsets.s"
        "scripts/mod/elfconfig.h"
        "scripts/mod/mk_elfconfig"
        "scripts/mod/modpost"
        "scripts/selinux/genheaders/genheaders"
        "scripts/selinux/mdp/mdp"
        "usr/gen_init_cpio"
        "certs/x509_certificate_list"
        ".config.old"
        "crypto/asymmetric_keys/pkcs7.asn1.c"
        "crypto/asymmetric_keys/pkcs7.asn1.h"
        "crypto/asymmetric_keys/x509_akid.asn1.c"
        "crypto/asymmetric_keys/x509_akid.asn1.h"
        "crypto/asymmetric_keys/x509.asn1.c"
        "crypto/asymmetric_keys/x509.asn1.h"
        "crypto/rsaprivkey.asn1.c"
        "crypto/rsaprivkey.asn1.h"
        "crypto/rsapubkey.asn1.c"
        "crypto/rsapubkey.asn1.h"
        "kernel/config_data.gz"
        "kernel/config_data.h"
        "kernel/kheaders_data.tar.xz"
        "kernel/kheaders.md5"
        "lib/gen_crc32table"
        ".missing-syscalls.d"
        "scripts/dtc/dtc-lexer.lex.c"
        "scripts/dtc/dtc-parser.tab.c"
        "scripts/dtc/dtc-parser.tab.h"
        "scripts/genksyms/lex.lex.c"
        "scripts/genksyms/parse.tab.c"
        "scripts/genksyms/parse.tab.h"
        "scripts/kconfig/zconf.lex.c"
        "scripts/kconfig/zconf.tab.c"
        ".tmp_System.map"
        ".tmp_vmlinux1"
        ".tmp_vmlinux2"
        "usr/.initramfs_data.cpio.d"
        ".config"
        ".tmp_versions"
    )

    for rel in "${exact_files[@]}"; do
        remove_path "$SCRIPT_DIR/$rel"
    done

    target_dirs=(
        "arch/arm64/include/generated"
        "include/config"
        "include/generated"
    )

    for dir in "${target_dirs[@]}"; do
        remove_path "$SCRIPT_DIR/$dir"
    done

    for f in "$SCRIPT_DIR"/Image "$SCRIPT_DIR"/Image.* "$SCRIPT_DIR"/.Image.cmd "$SCRIPT_DIR"/.Image.*.cmd; do
        [[ -e "$f" || -L "$f" ]] && remove_path "$f"
    done

    glob_patterns=(
        "*.tmp"
        "*.dtb"
        "*.dtbo"
        "*.dtout"
        "*.reverse.dts"
        "*.o"
        "*.o.d"
        "*.a"
        "*.so"
        "*.ko"
        "*.cmd"
        "*.mod"
        "*.mod.c"
        "*.order"
        "*.symvers"
        "*.lds"
        "*.dwo"
        "*.su"
        "*.s"
        "*.gen.S"
        ".tmp_*.S"
        "*.i"
        "modules.builtin"
        "modules.order"
        "Image*"
    )

    for pat in "${glob_patterns[@]}"; do
        while IFS= read -r -d '' match; do
            remove_path "$match"
        done < <(
            find "$SCRIPT_DIR" \
                \( -path "$SCRIPT_DIR/.git" -o -path "$SCRIPT_DIR/.ukbuild-files" \) -prune \
                -o -name "$pat" -print0 2>/dev/null
        )
    done

    # Recursive __pycache__ directories
    while IFS= read -r -d '' pycache_dir; do
        remove_path "$pycache_dir"
    done < <(
        find "$SCRIPT_DIR" \
            \( -path "$SCRIPT_DIR/.git" \) -prune \
            -o -type d -name "__pycache__" -print0 2>/dev/null
    )
}

detect_distro() {
    local os_id=""
    local os_like=""

    if [[ -r /etc/os-release ]]; then
        source /etc/os-release
        os_id="${ID:-}"
        os_like="${ID_LIKE:-}"
    fi

    local combined="${os_id} ${os_like}"
    combined="${combined,,}"

    if [[ "$combined" =~ (arch|manjaro|endeavouros|garuda) ]]; then
        DISTRO_FAMILY="arch"
    elif [[ "$combined" =~ (debian|ubuntu|linuxmint|pop) ]]; then
        DISTRO_FAMILY="debian"
    elif [[ "$combined" =~ (fedora|rhel|centos|rocky|alma) ]]; then
        DISTRO_FAMILY="fedora"
    elif command -v pacman >/dev/null 2>&1; then
        DISTRO_FAMILY="arch"
    elif command -v apt-get >/dev/null 2>&1; then
        DISTRO_FAMILY="debian"
    elif command -v dnf >/dev/null 2>&1; then
        DISTRO_FAMILY="fedora"
    else
        DISTRO_FAMILY="other"
    fi
}

run_privileged() {
    if [[ "$(id -u)" -eq 0 ]]; then
        "$@"
    elif command -v doas >/dev/null 2>&1; then
        doas "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        echo "!! Root privileges or sudo/doas are required to install packages." >&2
        return 1
    fi
}

has_all_build_cmds() {
    local required_cmds=(
        make
        bc
        bison
        flex
        openssl
        curl
        tar
        zip
        unzip
        python3
        git
        aarch64-linux-gnu-as
        aarch64-linux-gnu-ld
        aarch64-linux-gnu-elfedit
    )
    local cmd=""

    for cmd in "${required_cmds[@]}"; do
        if ! command -v "$cmd" >/dev/null 2>&1; then
            return 1
        fi
    done

    return 0
}

install_deps() {
    if has_all_build_cmds; then
        echo ":: All required build commands already exist; skipping dependency installation."
        return 0
    fi

    detect_distro
    echo ":: Detected environment family: ${DISTRO_FAMILY}"

    case "$DISTRO_FAMILY" in
        arch)
            echo ":: Installing build dependencies via pacman..."
            run_privileged pacman -Sy --needed --noconfirm \
                base-devel \
                bc \
                bison \
                ccache \
                curl \
                flex \
                git \
                inetutils \
                libelf \
                lld \
                llvm \
                openssl \
                python \
                tar \
                unzip \
                zip \
                aarch64-linux-gnu-binutils
            ;;
        debian)
            echo ":: Installing build dependencies via apt-get..."
            run_privileged apt-get update
            run_privileged apt-get install -y \
                bc \
                bison \
                build-essential \
                ccache \
                curl \
                flex \
                git \
                libelf-dev \
                libssl-dev \
                lld \
                llvm \
                python3 \
                tar \
                unzip \
                zip \
                binutils-aarch64-linux-gnu
            ;;
        fedora)
            echo ":: Installing build dependencies via dnf..."
            run_privileged dnf install -y \
                @development-tools \
                bc \
                bison \
                ccache \
                curl \
                elfutils-libelf-devel \
                flex \
                git \
                lld \
                llvm \
                openssl-devel \
                python3 \
                tar \
                unzip \
                zip \
                binutils-aarch64-linux-gnu
            ;;
        other)
            echo "!! Unrecognized or unsupported Linux distribution." >&2
            echo "   Please install manually: make, gcc/clang, lld, bc, bison, flex, openssl dev headers, libelf dev headers, python3, curl, tar, zip, unzip, and aarch64 binutils." >&2
            return 1
            ;;
    esac
}

to_env_list() {
    local -n _map="$1"
    local -n _out="$2"
    _out=()
    for k in "${!_map[@]}"; do
        _out+=("$k=${_map[$k]}")
    done
}

find_clang() {
    for dir in "$SCRIPT_DIR/toolchain" "$SCRIPT_DIR/bin" "$HOME/.cache/clang-r383902-bin"; do
        if [ -d "$dir" ]; then
            local FOUND_CLANG=$(find "$dir" -type f -name "clang" -executable -print -quit 2>/dev/null)
            if [ -n "$FOUND_CLANG" ]; then
                echo "$(dirname $FOUND_CLANG)"
                return 0
            fi
        fi
    done
}

install_clang() {
    # Find clang here if possible :3
    CLTARGET_DIR="$(find_clang)"
    if [ ! -n "$CLTARGET_DIR" ]; then
        CLTARGET_DIR="$HOME/.cache/clang-r383902-bin/bin"
        local CLANG_TMP="$CACHE_DIR/clang-r383902.tar.gz"
        if [[ ! -d "$CLTARGET_DIR" ]]; then
            echo ":: Clang not found, Downloading clang-r383902..."
            mkdir -p "$CLTARGET_DIR"
            curl -s -L "$CLANG_DLURL" -o "$CLANG_TMP"
            echo "   Installing clang-r383902..."
            tar -xf "$CLANG_TMP" -C "$CLTARGET_DIR/../"
        fi
    fi
    echo ":: Found clang in '$CLTARGET_DIR'"

    CC="${CLTARGET_DIR}/clang"
    LD="${CLTARGET_DIR}/ld.lld"
    LLVM=1
    LLVM_IAS=1
    VPATH="$CLTARGET_DIR:$VPATH"
    CLANG_TRIPLE="aarch64-linux-gnu-"
    CROSS_COMPILE="aarch64-linux-gnu-"
}

find_built_image() {
    local boot_dir="$SCRIPT_DIR/arch/arm64/boot"
    local candidates=(
        "Image"
        "Image.gz"
        "Image.lzma"
        "zImage"
    )
    local name=""
    local match=""

    if [[ ! -d "$boot_dir" ]]; then
        echo "!! Boot directory not found: $boot_dir" >&2
        return 1
    fi

    echo ":: Searching for built kernel image in ${boot_dir}..."

    for name in "${candidates[@]}"; do
        match="$(find "$boot_dir" -maxdepth 2 -type f -name "$name" | head -n 1)"
        if [[ -n "$match" ]]; then
            BUILT_IMAGE="$match"
            echo ":: Selected kernel image: ${BUILT_IMAGE}"
            return 0
        fi
    done

    echo "!! No kernel image (Image, Image.gz, Image.lzma, zImage) found in ${boot_dir}." >&2
    return 1
}

perform_build() {
    declare -A ENVMAP
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
        # Skip blank lines and comments
        [[ -z "$key" || "$key" =~ ^[[:space:]]*# ]] && continue

        # Strip optional surrounding single or double quotes from value
        value="${value%\"}"
        value="${value#\"}"
        value="${value%\'}"
        value="${value#\'}"

        # Make EXTRA_VERSION use PATCH_VERSTR in env
        if [[ "$key" == "EXTRAVERSION" ]]; then
            value="${value}${PATCH_VERSTR}"
        fi

        ENVMAP["$key"]="$value"
    done < "$1"

    to_env_list ENVMAP ENVLIST

    MAKE_ARGS=(
        CC="${CC}"
        LD="${LD}"
        LLVM="${LLVM}"
        LLVM_IAS="${LLVM_IAS}"
        CLANG_TRIPLE="${CLANG_TRIPLE}"
        CROSS_COMPILE="${CROSS_COMPILE}"
        HOSTCFLAGS="-fcommon"
        "${ENVLIST[@]}"
    )

    local APPLIED_PATCHES=()
    revert_applied_patches() {
        if (( ${#APPLIED_PATCHES[@]} > 0 )); then
            echo ":: Reverting applied patches"
            for (( idx=${#APPLIED_PATCHES[@]}-1; idx>=0; idx-- )); do
                local patch_file="${APPLIED_PATCHES[$idx]}"
                echo "   Reverting patch: $(basename "$patch_file")"
                git apply -R --exclude=.config < "$patch_file"
            done
            APPLIED_PATCHES=()
        fi
    }
    trap revert_applied_patches RETURN

    echo ":: Creating .config from given defconfig '${ENVMAP[DEFCONFIG]}'"
    env PATH="$VPATH" "${MAKE_ARGS[@]}" make "${MAKE_ARGS[@]}" "${ENVMAP[DEFCONFIG]}" || return 1

    local patches_str="${ENVMAP[UKBUILD_PATCHES]:-$UKBUILD_PATCHES}"
    if [[ -n "$patches_str" ]]; then
        echo ":: Patches detected, Applying them now."
        IFS=';' read -ra PATCH_LIST <<< "$patches_str"
        for p in "${PATCH_LIST[@]}"; do
            # Trim leading/trailing whitespace
            p="${p#"${p%%[![:space:]]*}"}"
            p="${p%"${p##*[![:space:]]}"}"
            [[ -z "$p" ]] && continue

            local patch_file="$SCRIPT_DIR/patches/${p}.patch"
            if [[ ! -f "$patch_file" ]]; then
                echo "!! Error: Patch file not found: $patch_file" >&2
                return 1
            fi

            echo "   Applying patch: ${p}.patch"
            git apply "$patch_file" || return 1
            APPLIED_PATCHES+=("$patch_file")
        done

        echo "   Updating .config after patching"
        env PATH="$VPATH" "${MAKE_ARGS[@]}" make "${MAKE_ARGS[@]}" olddefconfig || return 1
    fi

    echo ":: Building kernel"
    env PATH="$VPATH" "${MAKE_ARGS[@]}" make "${MAKE_ARGS[@]}" -j"$(nproc)"

    find_built_image

    echo ":: Copying kernel image to artifacts directory"
    local kver="${ENVMAP[VERSION]}.${ENVMAP[PATCHLEVEL]}.${ENVMAP[SUBLEVEL]}${ENVMAP[EXTRAVERSION]}"
    cp "$BUILT_IMAGE" "$ARTIF_DIR/${ENVMAP[NAME]}_${kver}.img"

    if [ -d "$SCRIPT_DIR/anykernel" ]; then
        echo "   AnyKernel found, building AnyKernel artifacts"
        rm -rf "$CACHE_DIR/anykernel_package"
        mkdir -p "$CACHE_DIR/anykernel_package"
        cp -a "$SCRIPT_DIR/anykernel/." "$CACHE_DIR/anykernel_package/"
        echo -e "${ENVMAP[NAME]} $kver\nBuilt using UKBuild\nUKBuild by ubelstahl, 2026.\n" > "$CACHE_DIR/anykernel_package/version"
        cp "$BUILT_IMAGE" "$CACHE_DIR/anykernel_package/"
        (
            cd "$CACHE_DIR/anykernel_package/"
            zip -q -r "$ARTIF_DIR/${ENVMAP[NAME]}-$kver-anykernel.zip" .
        )
    fi

    cp "$SCRIPT_DIR/.config" "$ARTIF_DIR/${ENVMAP[NAME]}_${kver}_config.txt"
    rm "$SCRIPT_DIR/.config"
}

create_template() {
cat << EOF >> "ukconf.{$1}"
# -------------------------------------
# Configure your kernel from below.
# -------------------------------------

NAME="mykernel"
DEFCONFIG="gki_defconfig"
VERSION="0.00.000"

PLATFORM_VERSION=13
ANDROID_MAJOR_VERSION=t

ARCH=arm64
SUBARCH=arm64
EOF
}

case "$1" in
    help)
        echo "Usage:"
        echo "    ./$SCRIPT_NAME help"
        echo "    ./$SCRIPT_NAME list"
        echo "    ./$SCRIPT_NAME create <name>"
        echo "    ./$SCRIPT_NAME <config>"
        ;;
    list)
        find "$SCRIPT_DIR" -maxdepth 1 -name "ukconf.*" -printf "%f\n" | sed 's/^ukconf\.//'
        ;;
    create)
        if [[ -z "$2" ]]; then
            echo "!! Enter a name for the template."
            exit 1
        fi
        create_template $2
        ;;
    clean)
        mrproper
        ;;
    *)
        if [[ ! -f "$SCRIPT_DIR/ukconf.$1" ]]; then
            echo "Configuration '$1' not found. (Check if there is a file called 'ukconf.$1')" >&2
            exit 1
        fi

        echo ":: Building using the configuration '$1'"
        install_clang
        install_deps
        perform_build "$SCRIPT_DIR/ukconf.$1"
        echo ":: All done!"
        ;;
esac

cd "$OLDCURDIR"
