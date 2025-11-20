#!/bin/bash

CURL_REMOTE_NAME_OPTS=(--fail-with-body --location --remote-name --remote-header-name)
CURL_LOCAL_NAME_OPTS=(--fail-with-body --location --output)
TAR_CREATE_XZ_OPTS=(--create --verbose --xz --options xz:compression-level=9,xz:threads=0)

#
# Configure scripts tend to set CFLAGS and CXXFLAGS to "-g -O2" if
# invoked without CFLAGS or CXXFLAGS being set in the environment.
#
# However, we *are* setting them in the environment, for our own
# nefarious purposes, so start them out as "-g -O2".
#
# We don't export these since we don't want CMake to catch them.
export CFLAGS="-g -O2 -isystem $INSTALLATION_PREFIX/include"
export CXXFLAGS="-g -O2 -isystem $INSTALLATION_PREFIX/include"
export LDFLAGS="-L$INSTALLATION_PREFIX/lib"
# -mmacos-version-min is preferred over -mmacosx-version-min in newer
# clangs
# https://reviews.llvm.org/D129226
VERSION_MIN_FLAGS="-mmacos-version-min=$MIN_MACOS_TARGET"
UNIVERSAL_FLAGS="-arch arm64 -arch x86_64"

# Should we package our own SDK?
# https://github.com/tpoechtrager/osxcross#packaging-the-sdk
SDKFLAGS=
#    -DSDKROOT="$SDKPATH"

export PKG_CONFIG_PATH="$INSTALLATION_PREFIX/lib/pkgconfig"

CONFIGURE_OPTS=( --prefix="$INSTALLATION_PREFIX" )
export MAKEFLAGS="--silent --jobs=$(( $(sysctl -n hw.logicalcpu) * 3 / 2))"

COMMON_CMAKE_FLAGS=(
    -DCMAKE_OSX_ARCHITECTURES="arm64;x86_64"
    -DCMAKE_BUILD_TYPE=RelWithDebInfo
    -DCMAKE_OSX_DEPLOYMENT_TARGET="$MIN_MACOS_TARGET"
    -DCMAKE_PREFIX_PATH="$INSTALLATION_PREFIX"
    -DCMAKE_INSTALL_PREFIX="$INSTALLATION_PREFIX"
    -DCMAKE_INSTALL_NAME_DIR="$INSTALLATION_PREFIX/lib"
)

function install_prerequisites() (
    # To do: Switch this to a single prereq + SHA256 sum
    prereq_dir=/tmp/prerequisites
    test -d $prereq_dir || mkdir $prereq_dir
    set -v
    for prereq in "${@}" ; do
        echo "Installing $prereq"
        cd $prereq_dir
        curl "${CURL_REMOTE_NAME_OPTS[@]}" https://dev-libs.wireshark.org/macos/packages/${prereq}
        cd "$INSTALLATION_PREFIX"
        tar -xf /tmp/prerequisites/$(basename ${prereq})
    done
    set +v
)

function check_dylibs() {
    # Should we check for dependencies in /opt/homebew or /usr/local?
    for dylib in $(find . -type f -name "*.dylib" -o -name "*.so" ); do
        for arch in arm64 x86_64 ; do
            if ! lipo "$dylib" -verify_arch $arch ; then
                printf "%s doesn't support %s\\n" "$dylib" "$arch"
                exit 1
            fi
            if ! vtool -arch $arch -show-build "$dylib" | grep "minos $MIN_MACOS_TARGET" > /dev/null ; then
                printf "Invalid %s minimum os version for %s\\n" "$arch" "$dylib"
                vtool -arch $arch -show-build "$dylib" | grep "minos"
                exit 1
            fi
        done
    done
}

function check_static_libs() {
    for static_lib in $(find . -type f -name "*.a" ); do
        for arch in arm64 x86_64 ; do
            if ! lipo "$static_lib" -verify_arch $arch ; then
                printf "%s doesn't support %s\\n" "$static_lib" "$arch"
                exit 1
            fi
            if otool -arch $arch -l "$static_lib" | grep "minos" | grep -v "minos $MIN_MACOS_TARGET" > /dev/null ; then
                printf "Invalid %s minimum os version for %s\\n" "$arch" "$static_lib"
                otool -arch $arch -l "$static_lib" | grep "minos" | grep -v "minos $MIN_MACOS_TARGET"
                exit 1
            fi
        done
    done
}

# Copied from packaging/macos/osx-app.sh.in
function rpathify_file () {
    local rpathify_exclude_prefixes="/System/|/Library/|/usr/lib/|@executable_path|@rpath"

    # Fix a given executable, library, or plugin to be relocatable
    if [ ! -f "$1" ]; then
        return 0;
    fi

    #
    # OK, what type of file is this?
    #
    if ! filetype=$( otool -hv "$1" | awk '/MH_MAGIC/ {print $5; exit}' ; exit "${PIPESTATUS[0]}" ) ; then
        echo "Unable to rpathify $1 in $( pwd ): file type failed."
        exit 1
    fi

    case "$filetype" in

    EXECUTE|DYLIB|BUNDLE)
        #
        # Executable, library, or plugin.  (Plugins
        # can be either DYLIB or BUNDLE; shared
        # libraries are DYLIB.)
        #
        # For DYLIB and BUNDLE, fix the shared
        # library identification.
        #
        if [[ "$filetype" = "DYLIB" || "$filetype" = "BUNDLE" ]]; then
            echo "Changing shared library identification of $1"
            base=$( echo "$1" | awk -F/ '{print $NF}' )
            #
            # The library will end up in a directory in
            # the rpath; this is what we should change its
            # ID to.
            #
            to=@rpath/$base
            /usr/bin/install_name_tool -id "$to" "$1"

            #
            # If we're a library and we depend on something in
            # @executable_path/../Frameworks, replace that with
            # @rpath.
            #
            while read -r dep_lib ; do
                base=$( echo "$dep_lib" | awk -F/ '{print $NF}' )
                to="@rpath/$base"
                echo "Changing reference to $dep_lib to $to in $1"
                /usr/bin/install_name_tool -change "$dep_lib" "$to" "$1"
            done < <( otool -L "$1" | grep @executable_path/../Frameworks | awk '{print $1}' )

            #
            # Try to work around brotli's lack of a full path
            # https://github.com/google/brotli/issues/934
            #
            while read -r base ; do
                to="@rpath/$base"
                echo "Changing reference to $base to $to in $1"
                /usr/bin/install_name_tool -change "$base" "$to" "$1"
            done < <( otool -L "$1" | grep '^	libbrotli' | awk '{print $1}' )
        fi

        #
        # Find our local rpaths and remove them.
        #
        # otool -l "$1" | grep -A2 LC_RPATH \
        #     | awk '$1=="path" && $2 !~ /^@/ {print $2}' \
        #     | grep -E -v "$rpathify_exclude_prefixes" | \
        # while read -r lc_rpath ; do
        #     echo "Stripping LC_RPATH $lc_rpath from $1"
        #     install_name_tool -delete_rpath "$lc_rpath" "$1"
        # done

        #
        # Add -Wl,-rpath,@executable_path/../Frameworks
        # to the rpath, so it'll find the bundled
        # frameworks and libraries if they're referred
        # to by @rpath/, rather than having a wrapper
        # script tweak DYLD_LIBRARY_PATH.
        #
        if [[ "$filetype" = "EXECUTE" ]]; then
            if [ -d ../Frameworks ] ; then
                framework_path=../Frameworks
            elif [ -d ../../Frameworks ] ; then
                framework_path=../../Frameworks
            else
                echo "Unable to find relative path to Frameworks for $1 from $( pwd )"
                exit 1
            fi

            echo "Adding @executable_path/$framework_path to rpath of $1"
            /usr/bin/install_name_tool -add_rpath @executable_path/$framework_path "$1"
        fi

        #
        # Show the minimum supported version of macOS
        # for each executable or library
        #
        if [[ "$filetype" = "EXECUTE" || "$filetype" = "DYLIB" ]] ; then
            echo "Minimum macOS version for $1:"
            otool -l "$1" | grep -A3 LC_VERSION_MIN_MACOSX || true
        fi

        #
        # Get the list of dynamic libraries on which this
        # file depends, and select only the libraries that
        # are in $LIBPREFIX, as those are the only ones
        # that we'll be shipping in the app bundle; the
        # other libraries are system-supplied or supplied
        # as part of X11, will be expected to be on the
        # system on which the bundle will be installed,
        # and should be referred to by their full pathnames.
        #
        local libs=()
        while read -r lib ; do
            libs+=("$lib")
        done < <( otool -L "$1" \
            | grep -F compatibility \
            | cut -d\( -f1 \
            | grep -E -v "$rpathify_exclude_prefixes" \
            | sort \
            | uniq \
            )

        for lib in ${libs[@]+"${libs[@]}"}; do
            #
            # Get the file name of the library.
            #
            base=$( echo "$lib" | awk -F/ '{print $NF}' )
            #
            # The library will end up in a directory in
            # the rpath; this is what we should change its
            # file name to.
            #
            to=@rpath/$base
            #
            # Change the reference to that library.
            #
            echo "Changing reference to $lib to $to in $1"
            /usr/bin/install_name_tool -change "$lib" "$to" "$1"
        done
        ;;
    esac
}

function rpathify_dylibs() {
    for dylib in $( find lib -type f -name "*.dylib") ; do
        rpathify_file $dylib
    done
}

function fixup_pkg_config() (
    # cd "$INSTALLATION_PREFIX/lib/pkgconfig"
    find . -type f -name "*.pc" | while read -r pcfile ; do
        mv "$pcfile" "$pcfile.fixed"
        sed -e "s:$INSTALLATION_PREFIX:\$\{pcfiledir\}/../..:g" < "$pcfile.fixed" > "$pcfile"
        rm "$pcfile.fixed"
    done
)

function remove_extraneous_files() (
    rm -rvf man
    rm -rvf share/doc
    rm -rvf share/info
    rm -rvf share/man
)
