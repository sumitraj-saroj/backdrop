cmake_minimum_required(VERSION 3.21)
project(backdrop LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 6.10 REQUIRED COMPONENTS Core Gui Multimedia Network Qml Quick QuickControls2 DBus Test)
find_package(PkgConfig REQUIRED)
pkg_check_modules(SNDFILE REQUIRED IMPORTED_TARGET sndfile)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB backdrop_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM backdrop_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(backdrop_core STATIC ${backdrop_sources})
target_include_directories(backdrop_core PUBLIC src)
target_link_libraries(backdrop_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Multimedia Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus
  PkgConfig::SNDFILE)
target_compile_options(backdrop_core PUBLIC -Wall -Wextra)

add_executable(backdrop src/main.cpp src/resources.qrc)
target_link_libraries(backdrop PRIVATE backdrop_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(backdrop_tests tests/backdrop_tests.cpp src/resources.qrc)
target_link_libraries(backdrop_tests PRIVATE backdrop_core Qt6::Test)
add_test(NAME backdrop_tests COMMAND backdrop_tests)
set_tests_properties(backdrop_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS backdrop RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/backdrop.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/backdrop.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES share/io.omarchy.backdrop.metainfo.xml DESTINATION ${CMAKE_INSTALL_DATADIR}/metainfo)
install(FILES LICENSE THIRD_PARTY_NOTICES.md DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/backdrop)
install(DIRECTORY sounds/ DESTINATION ${CMAKE_INSTALL_DATADIR}/backdrop/sounds
  FILES_MATCHING PATTERN "*.ogg" PATTERN "LICENSES.md")
