# built inside the gearmulator tree (see NOTES.md), verilated sources in ${M563_VOBJ}
get_filename_component(M563_ROOT ${CMAKE_CURRENT_LIST_DIR}/../.. ABSOLUTE)
set(M563_VOBJ ${M563_ROOT}/sim/cosim/obj)
set(VINC ${M563_ROOT}/tools/verilator/include)
file(GLOB VSRC ${M563_VOBJ}/*.cpp)
add_executable(cosim ${M563_ROOT}/sim/cosim/cosim.cpp ${VSRC} ${VINC}/verilated.cpp ${VINC}/verilated_threads.cpp)
target_include_directories(cosim PRIVATE ${M563_VOBJ} ${VINC} ${VINC}/vltstd)
target_compile_options(cosim PRIVATE -Wno-unused -O2)
target_link_libraries(cosim PUBLIC virusLib)
