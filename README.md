# An empty RawText makes the RawText after it join the fragment before it

No JavaScript reaches an empty `RawText`, so this reproducer is two C++ cases for React Native's own
`BaseTextShadowNodeTest.cpp`, in `empty-raw-text-cases.cpp`, and the script that builds and runs them on a fresh clone
of `react/react-native`'s `main`, as the `test_react_common_cxx` CI job builds ReactCommon's tests.

From this folder:

```bash
docker run --rm -v "$PWD:/repro:ro" reactnativecommunity/react-native-android:latest bash /repro/repro.sh /repro/empty-raw-text-cases.cpp
```

It installs clang 18, clones `main`, adds the two cases at the end of `BaseTextShadowNodeTest.cpp`'s namespace, runs
`./gradlew :private:react-native-fantom:configureFantomTester`, builds `react_renderer_components_text_tests` and runs
`BaseTextShadowNodeTest.rawText*`. It exits 1 while a case with an empty `RawText` fails, 0 once both pass, and 2 when
a step fails. `ReproducerApp` is the template's app, unchanged.
