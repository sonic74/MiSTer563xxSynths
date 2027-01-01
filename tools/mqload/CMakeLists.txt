# microQ feasibility, built inside gearmulator (patches/gearmulator.patch adds this directory)
add_executable(mqload ${CMAKE_CURRENT_LIST_DIR}/mqload.cpp)
target_link_libraries(mqload PUBLIC mqLib)
