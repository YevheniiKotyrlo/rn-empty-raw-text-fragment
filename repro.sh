#!/usr/bin/env bash
# runs outside Git Bash: in the reactnativecommunity/react-native-android container, as React Native's test_react_common_cxx job does

# Exit 1 while BaseTextShadowNode::buildAttributedString merges the RawText after an empty one into the fragment
# before it, 0 once both cases in empty-raw-text-cases.cpp pass, 2 when another step fails.
# Usage: repro.sh <empty-raw-text-cases.cpp>; it clones react/react-native's main and builds its ReactCommon text tests.
set -u

bound="${REPRODUCER_BOUND:-5400}"
tests="BaseTextShadowNodeTest.rawText*"
cases_needed=(
    BaseTextShadowNodeTest.rawTextIsMerged
    BaseTextShadowNodeTest.rawTextAfterEmptyRawTextKeepsItsOwnAttributes
    BaseTextShadowNodeTest.rawTextAfterLeadingEmptyRawTextIsAppended
)

fail_step() {
    echo "step failed: $1"
    exit 2
}

# Runs a step under the bound; a deadline ends the step's process and what it started.
bounded() {
    timeout -k 30 "${bound}" "$@"
    local status=$?
    if ((status == 124 || status == 137)); then
        fail_step "$* did not end within ${bound} seconds"
    fi
    return "${status}"
}

quiet_step() {
    local name="$1" log="$2"
    shift 2
    bounded "$@" > "${log}" 2>&1 || { tail -n 40 "${log}"; fail_step "${name}"; }
}

main() {
    local cases="${1:-}"
    [[ -f "${cases}" ]] || fail_step "usage: repro.sh <empty-raw-text-cases.cpp>"
    cases="$(realpath "${cases}")"
    local work
    work="$(mktemp -d)" || fail_step "mktemp -d"
    trap 'rm -rf "${work}"' EXIT

    # clang 18, as test_react_common_cxx installs it: the tests use C++20 features the image's clang 14 lacks.
    local codename
    codename="$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release)" || fail_step "reading the release's codename"
    [[ -n "${codename}" ]] || fail_step "/etc/os-release names no VERSION_CODENAME"
    quiet_step "apt-get update" "${work}/apt.log" apt-get update
    quiet_step "installing git, cmake, curl and gnupg" "${work}/apt.log" apt-get install -y git cmake curl gnupg
    quiet_step "fetching apt.llvm.org's key" "${work}/apt.log" \
        curl -fsSL -o /etc/apt/trusted.gpg.d/apt.llvm.org.asc https://apt.llvm.org/llvm-snapshot.gpg.key
    printf 'deb http://apt.llvm.org/%s/ llvm-toolchain-%s-18 main\n' "${codename}" "${codename}" \
        > /etc/apt/sources.list.d/llvm-18.list || fail_step "adding apt.llvm.org's clang 18"
    quiet_step "apt-get update" "${work}/apt.log" apt-get update
    quiet_step "installing clang 18" "${work}/apt.log" apt-get install -y clang-18

    local checkout="${work}/react-native"
    quiet_step "cloning react/react-native" "${work}/clone.log" \
        git clone --quiet --depth 1 https://github.com/react/react-native.git "${checkout}"
    local commit system
    commit="$(git -C "${checkout}" log -1 --format='%h %cs' 2>&1)" || fail_step "reading the commit: ${commit}"
    system="$(uname -sm)"
    local compiler
    compiler="$(clang++-18 --version 2>&1)" || fail_step "clang++-18 --version: ${compiler}"
    echo "${system}, ${compiler%%$'\n'*}, react/react-native main at ${commit}"

    local test_file="${checkout}/packages/react-native/ReactCommon/react/renderer/components/text/tests/BaseTextShadowNodeTest.cpp"
    local last
    last="$(tail -n 1 "${test_file}")"
    [[ "${last}" == "} // namespace facebook::react" ]] || fail_step "BaseTextShadowNodeTest.cpp ends \"${last}\""
    if ! { head -n -1 "${test_file}" && cat "${cases}" && echo && echo "${last}"; } > "${work}/test.cpp"; then
        fail_step "adding the cases to BaseTextShadowNodeTest.cpp"
    fi
    mv "${work}/test.cpp" "${test_file}" || fail_step "replacing BaseTextShadowNodeTest.cpp"
    echo "== the cases of empty-raw-text-cases.cpp added at the end of BaseTextShadowNodeTest.cpp's namespace"

    cd "${checkout}" || fail_step "cd ${checkout}"
    quiet_step "yarn install" "${work}/yarn.log" yarn install --frozen-lockfile --non-interactive
    export CC=clang-18 CXX=clang++-18
    echo "== ./gradlew :private:react-native-fantom:configureFantomTester"
    quiet_step "configuring the Fantom tester" "${work}/configure.log" \
        ./gradlew --no-daemon :private:react-native-fantom:configureFantomTester
    local tester="${checkout}/private/react-native-fantom/build/tester"
    local sdk="${ANDROID_HOME:-}"
    local cmakes=("${sdk}"/cmake/*/bin/cmake)
    local cmake="${cmakes[-1]}"
    [[ -x "${cmake}" ]] || fail_step "no cmake below \$ANDROID_HOME/cmake (\"${sdk}\")"
    local jobs
    jobs="$(nproc)" || fail_step "nproc"
    echo "== cmake --build ${tester#"${checkout}/"} --target react_renderer_components_text_tests"
    quiet_step "building react_renderer_components_text_tests" "${work}/build.log" \
        "${cmake}" --build "${tester}" --target react_renderer_components_text_tests -j "${jobs}"
    local binary
    binary="$(find "${tester}" -name react_renderer_components_text_tests -type f -perm -u+x -print -quit)" ||
        fail_step "looking for react_renderer_components_text_tests"
    [[ -n "${binary}" ]] || fail_step "the build left no react_renderer_components_text_tests"

    echo "== react_renderer_components_text_tests --gtest_filter=${tests}"
    timeout -k 30 "${bound}" "${binary}" "--gtest_filter=${tests}" > "${work}/tests.log" 2>&1
    local status=$?
    cat "${work}/tests.log"
    if ((status == 124 || status == 137)); then
        fail_step "the tests did not end within ${bound} seconds"
    fi
    echo "exit ${status}"

    local name
    for name in "${cases_needed[@]}"; do
        grep -q -F "[ RUN      ] ${name}" "${work}/tests.log" || fail_step "${name} did not run"
    done
    grep -q -F "[       OK ] BaseTextShadowNodeTest.rawTextIsMerged" "${work}/tests.log" ||
        fail_step "rawTextIsMerged, which has no empty RawText, did not pass"
    if ((status == 0)); then
        echo "SUMMARY: both cases with an empty RawText pass; exit 0"
        exit 0
    fi
    local failed=()
    for name in "${cases_needed[@]:1}"; do
        grep -q -F "[       OK ] ${name}" "${work}/tests.log" || failed+=("${name#BaseTextShadowNodeTest.}")
    done
    ((${#failed[@]} > 0)) || fail_step "the tests exited ${status} with every case passed"
    local joined
    printf -v joined '%s, ' "${failed[@]}"
    echo "SUMMARY: rawTextIsMerged passes; not passing with an empty RawText: ${joined%, } (the test binary exited ${status}); exit 1"
    exit 1
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
