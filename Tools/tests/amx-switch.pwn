// Regression for openmultiplayer/open.mp#1312. Compile with pawncc and load
// as a side script on Linux without CrashDetect (it replaces amx_Exec).
native print(const message[]);
forward OnFilterScriptInit();

Pick(value)
{
    switch (value)
    {
        case cellmin: return 1;
        case 0: return 2;
        case cellmax: return 3;
    }
    return 0;
}

HouseAction(value)
{
    switch (value)
    {
        case -1640701881: return 1; // destroy
        case 2124744564: return 2;  // reload
    }
    return 0;
}

public OnFilterScriptInit()
{
    if (Pick(cellmin) != 1 || Pick(0) != 2 || Pick(cellmax) != 3 ||
        Pick(-1) != 0 || Pick(1) != 0 ||
        HouseAction(-1640701881) != 1 || HouseAction(2124744564) != 2 ||
        HouseAction(0) != 0)
    {
        print("FAIL: AMX switch comparison");
        return 0;
    }
    print("PASS: AMX switch comparison");
    return 1;
}
