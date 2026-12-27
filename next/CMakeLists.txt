cmake_minimum_required(VERSION 3.20)
project(StasiNext LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
option(BUILD_TESTING "Build development tests and the standalone test worker" OFF)
include(CTest)
add_library(StasiCampaign SHARED engine/campaign.cpp)
if(WIN32)
  target_link_libraries(StasiCampaign PRIVATE ws2_32)
endif()
if(NOT MSVC)
  target_compile_options(StasiCampaign PRIVATE -ffp-contract=off)
endif()
if(BUILD_TESTING)
  add_executable(StasiWorker engine/worker.cpp)
  find_package(Python3 COMPONENTS Interpreter REQUIRED)
  add_test(NAME shadow_worker COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/shadow_worker_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(shadow_worker PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME shadow_client COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/shadow_client_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(shadow_client PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME persistent_worker COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/persistent_worker_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(persistent_worker PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME legacy_parity COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/legacy_parity_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(legacy_parity PROPERTIES TIMEOUT 60)
endif()
if(BUILD_TESTING)
  add_test(NAME journal_review COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/journal_review_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(journal_review PROPERTIES TIMEOUT 60)
endif()
if(BUILD_TESTING)
  add_test(NAME durable_outbox COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/outbox_tests.py)
  set_tests_properties(durable_outbox PROPERTIES TIMEOUT 60)
endif()
if(BUILD_TESTING)
  add_test(NAME recovery_host COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/recovery_host_tests.py $<TARGET_FILE:StasiWorker>)
  set_tests_properties(recovery_host PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME native_dispatch COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/native_dispatch_tests.py)
  add_test(NAME owned_bridge COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/owned_bridge_tests.py)
  set_tests_properties(native_dispatch owned_bridge PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME airfield_receipts COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/airfield_receipt_tests.py)
  set_tests_properties(airfield_receipts PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME cursor_lock COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/cursor_lock_tests.py)
  add_test(NAME dispatch_window COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/dispatch_window_tests.py)
  set_tests_properties(cursor_lock dispatch_window PROPERTIES TIMEOUT 60)
endif()
if(BUILD_TESTING)
  add_test(NAME syria_map COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/syria_map_tests.py)
  add_test(NAME launcher_lock COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/launcher_lock_tests.py)
  set_tests_properties(syria_map launcher_lock PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME physical_review COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/physical_review_tests.py)
  add_test(NAME physical_wire COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/physical_wire_tests.py)
  set_tests_properties(physical_review physical_wire PROPERTIES TIMEOUT 30)
endif()
if(BUILD_TESTING)
  add_test(NAME parking_review COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/parking_review_tests.py)
  set_tests_properties(parking_review PROPERTIES TIMEOUT 30)
  find_program(STASI_LUA_EXECUTABLE NAMES lua5.1 luajit lua lua5.4)
  if(STASI_LUA_EXECUTABLE)
    add_test(NAME parking_native COMMAND ${STASI_LUA_EXECUTABLE} tests/parking_observation_tests.lua)
    set_tests_properties(parking_native PROPERTIES
      WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} TIMEOUT 30)
  endif()
endif()
if(BUILD_TESTING)
  add_test(NAME parking_state COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/parking_state_tests.py)
  set_tests_properties(parking_state PROPERTIES TIMEOUT 30)
  if(STASI_LUA_EXECUTABLE)
    add_test(NAME parking_schedule COMMAND ${STASI_LUA_EXECUTABLE} tests/parking_schedule_tests.lua)
    set_tests_properties(parking_schedule PROPERTIES
      WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR} TIMEOUT 30)
  endif()
endif()
if(BUILD_TESTING)
  add_test(NAME lifecycle_review COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/lifecycle_review_tests.py)
  add_test(NAME candidate_runtime COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/candidate_runtime_tests.py)
  add_test(NAME candidate_full_source COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/engine/candidate_runtime.py)
  set_tests_properties(lifecycle_review candidate_runtime candidate_full_source PROPERTIES TIMEOUT 60)
endif()

if(BUILD_TESTING)
  add_test(NAME live_economy COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/live_economy_tests.py)
  set_tests_properties(live_economy PROPERTIES TIMEOUT 60)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME ramp_allocator COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/ramp_allocator_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(ramp_allocator PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME aircraft_observation COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/aircraft_observation_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(aircraft_observation PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME ground_poll COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/ground_poll_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(ground_poll PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME placement COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/placement_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(placement PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME traffic_queries COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/traffic_queries_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(traffic_queries PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME capture_dispatch COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/capture_dispatch_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(capture_dispatch PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME warehouse_startup COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/warehouse_startup_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(warehouse_startup PROPERTIES TIMEOUT 45)
endif()

if(BUILD_TESTING)
  add_test(NAME restore_startup COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/restore_startup_tests.py)
  set_tests_properties(restore_startup PROPERTIES TIMEOUT 30)
endif()

if(BUILD_TESTING AND STASI_LUA_EXECUTABLE)
  add_test(NAME helicopter_delivery COMMAND ${Python3_EXECUTABLE}
    ${CMAKE_CURRENT_SOURCE_DIR}/tests/helicopter_delivery_tests.py ${STASI_LUA_EXECUTABLE})
  set_tests_properties(helicopter_delivery PROPERTIES TIMEOUT 45)
endif()
