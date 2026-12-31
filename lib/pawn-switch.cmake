# Temporary until lib/pawn includes the fix for openmultiplayer/open.mp#1312.
# Patch a build copy so configuring never dirties the compiler submodule.
set(amx_source "${PAWN_RUNTIME_SRC_DIR}/amx.c")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${amx_source}")
file(READ "${amx_source}" amx_code)

# The two dispatch loops binary-search signed cells. Subtracting the values
# can overflow; comparing them directly keeps the search direction correct.
foreach(indent IN ITEMS "      " "        ")
	set(old "val=*(cptr+offs*2+2)-pri;
${indent}if (val<0) {
${indent}  i=offs+1;
${indent}} else if (val>0) {")
	set(new "val=*(cptr+offs*2+2);
${indent}if (val<pri) {
${indent}  i=offs+1;
${indent}} else if (val>pri) {")
	string(FIND "${amx_code}" "${old}" match)
	if(match EQUAL -1)
		message(FATAL_ERROR "lib/pawn OP_SWITCH changed; review or retire pawn-switch.cmake")
	endif()
	string(REPLACE "${old}" "${new}" amx_code "${amx_code}")
endforeach()
file(GENERATE OUTPUT "${CMAKE_CURRENT_BINARY_DIR}/amx.c" CONTENT "${amx_code}")
unset(amx_code)
