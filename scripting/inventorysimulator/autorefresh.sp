/*---------------------------------------------------------------------------------------------
 *  Copyright (c) Ian Lucas. All rights reserved.
 *  Licensed under the MIT License. See License.txt in the project root for license information.
 *--------------------------------------------------------------------------------------------*/

// Asks the Inventory every few seconds which connected players changed their
// loadout, and refreshes only those, without a chat message or a cooldown.
// Needs a server that answers GET /api/equipped/changed.

#define AUTOREFRESH_MAX_BACKOFF 300.0
#define AUTOREFRESH_MAX_CURSOR 6000
#define AUTOREFRESH_CURSOR_FAILURES 5
#define AUTOREFRESH_FETCHES_PER_TICK 4
#define AUTOREFRESH_POLL_TIMEOUT 60.0

static char g_Cursor[AUTOREFRESH_MAX_CURSOR + 1];
static bool g_Polling;
static float g_PollStartedAt;
static int g_AskedSerial[MAXPLAYERS + 1];
static int g_Generation;
static int g_Failures;
static float g_NextPollAt;
static bool g_Pending[MAXPLAYERS + 1];
static int g_PlayerFailures[MAXPLAYERS + 1];
static float g_PlayerRetryAt[MAXPLAYERS + 1];

void AutoRefresh_Initialize()
{
    CreateTimer(1.0, AutoRefresh_OnTick, _, TIMER_REPEAT);
}

void AutoRefresh_Reset()
{
    g_Generation++;
    g_Polling = false;
    g_Cursor[0] = '\0';
    g_Failures = 0;
    g_NextPollAt = 0.0;
}

void AutoRefresh_ResetClient(int client)
{
    g_Pending[client] = false;
    g_PlayerFailures[client] = 0;
    g_PlayerRetryAt[client] = 0.0;
}

void AutoRefresh_MarkPending(int client)
{
    g_Pending[client] = true;
    g_PlayerFailures[client] = 0;
    g_PlayerRetryAt[client] = 0.0;
}

// The end of any load. A failed one is tried again.
void AutoRefresh_OnRefreshed(int client, bool success)
{
    if (success)
    {
        g_PlayerFailures[client] = 0;
        return;
    }
    g_Pending[client] = true;
    g_PlayerRetryAt[client] = GetEngineTime()
        + AutoRefresh_Backoff(++g_PlayerFailures[client]);
}

static float AutoRefresh_Backoff(int failures)
{
    float wait = g_CvarAutoRefreshInterval.FloatValue;
    for (int step = 0; step < failures && wait < AUTOREFRESH_MAX_BACKOFF; step++)
    {
        wait *= 2.0;
    }
    return wait < AUTOREFRESH_MAX_BACKOFF ? wait : AUTOREFRESH_MAX_BACKOFF;
}

static bool AutoRefresh_Follows(int client)
{
    return IsClientConnected(client)
        && !IsFakeClient(client)
        && strlen(g_PlayerStates[client].steamId) == 17
        && !g_PlayerStates[client].loadedFromFile;
}

public Action AutoRefresh_OnTick(Handle timer)
{
    if (g_CvarAutoRefreshInterval.FloatValue <= 0.0)
    {
        return Plugin_Continue;
    }

    float now = GetEngineTime();
    int started = 0;
    for (int client = 1;
        client <= MaxClients && started < AUTOREFRESH_FETCHES_PER_TICK;
        client++)
    {
        if (g_Pending[client]
            && now >= g_PlayerRetryAt[client]
            && AutoRefresh_Follows(client)
            && !g_PlayerStates[client].fetching)
        {
            started++;
            g_Pending[client] = false;
            g_PlayerStates[client].quietRefresh = true;
            Api_FetchInventory(client, true);
        }
    }

    if (g_Polling && now >= g_PollStartedAt + AUTOREFRESH_POLL_TIMEOUT)
    {
        g_Generation++;
        g_Polling = false;
        AutoRefresh_Fail(now, "no answer");
    }
    if (!g_Polling && now >= g_NextPollAt)
    {
        AutoRefresh_Poll(now);
    }
    return Plugin_Continue;
}

static void AutoRefresh_Poll(float now)
{
    char apiKey[256];
    g_CvarApiKey.GetString(apiKey, sizeof(apiKey));
    if (apiKey[0] == '\0')
    {
        return;
    }

    // The key is for our own Inventory, never for the public one.
    char baseUrl[INVSIM_MAX_URL];
    ConVars_GetApiUrl(baseUrl, sizeof(baseUrl));
    if (ConVars_IsOfficialHost(baseUrl))
    {
        return;
    }

    char ids[MAXPLAYERS * 18 + 1];
    for (int client = 1; client <= MaxClients; client++)
    {
        g_AskedSerial[client] = 0;
        if (AutoRefresh_Follows(client))
        {
            g_AskedSerial[client] = GetClientSerial(client);
            if (ids[0] != '\0')
            {
                StrCat(ids, sizeof(ids), ",");
            }
            StrCat(ids, sizeof(ids), g_PlayerStates[client].steamId);
        }
    }
    if (ids[0] == '\0')
    {
        return;
    }

    char url[INVSIM_MAX_URL + sizeof(ids) + sizeof(g_Cursor) + 64];
    Format(
        url,
        sizeof(url),
        "%s/api/equipped/changed?ids=%s%s%s",
        baseUrl,
        ids,
        g_Cursor[0] == '\0' ? "" : "&since=",
        g_Cursor
    );

    DataPack context = new DataPack();
    context.WriteCell(g_Generation);
    context.WriteCell(g_Cursor[0] == '\0');

    g_Polling = true;
    g_PollStartedAt = now;
    if (InvSim_HTTPRequest(
        InvSimHttp_Get,
        url,
        "",
        AutoRefresh_OnResponse,
        context,
        apiKey
    ) <= 0)
    {
        delete context;
        g_Polling = false;
        AutoRefresh_Fail(now, "request setup failed");
    }
}

public void AutoRefresh_OnResponse(
    int requestId,
    bool transportSuccess,
    int statusCode,
    const char[] responseBody,
    const char[] error,
    any data
)
{
    DataPack context = view_as<DataPack>(data);
    context.Reset();
    int generation = context.ReadCell();
    bool starting = context.ReadCell();
    delete context;
    if (generation != g_Generation)
    {
        return;
    }
    g_Polling = false;

    float now = GetEngineTime();
    if (statusCode == 400)
    {
        g_Cursor[0] = '\0';
    }
    if (!transportSuccess || statusCode != 200)
    {
        char reason[192];
        if (statusCode == 401)
        {
            strcopy(reason, sizeof(reason), "the server refused invsim_apikey");
        }
        else
        {
            Format(reason, sizeof(reason), "HTTP %d %s", statusCode, error);
        }
        AutoRefresh_Fail(now, reason, statusCode == 404);
        return;
    }

    char cursor[sizeof(g_Cursor)];
    ArrayList changed = new ArrayList(ByteCountToCells(32));
    if (!AutoRefresh_Parse(responseBody, changed, cursor, sizeof(cursor)))
    {
        delete changed;
        AutoRefresh_Fail(now, "unexpected answer");
        return;
    }

    if (g_Failures > 0)
    {
        LogMessage("Automatic refresh works again");
    }
    g_Failures = 0;
    g_NextPollAt = now + g_CvarAutoRefreshInterval.FloatValue;
    strcopy(g_Cursor, sizeof(g_Cursor), cursor);

    // A new cursor says nothing about changes made before it, so everyone is
    // read again once. The same goes for a player who joined during the request.
    for (int client = 1; client <= MaxClients; client++)
    {
        if (AutoRefresh_Follows(client)
            && (starting
                || g_AskedSerial[client] != GetClientSerial(client)
                || changed.FindString(g_PlayerStates[client].steamId) != -1))
        {
            AutoRefresh_MarkPending(client);
        }
    }
    delete changed;
}

static void AutoRefresh_Fail(
    float now,
    const char[] reason,
    bool unsupported = false
)
{
    g_Failures++;
    if (g_Failures == 1)
    {
        LogError("Automatic refresh failed, trying again: %s", reason);
    }
    if (g_Failures % AUTOREFRESH_CURSOR_FAILURES == 0)
    {
        g_Cursor[0] = '\0';
    }
    g_NextPollAt = now
        + (unsupported
            ? AUTOREFRESH_MAX_BACKOFF
            : AutoRefresh_Backoff(g_Failures));
}

static bool AutoRefresh_Parse(
    const char[] json,
    ArrayList changed,
    char[] cursor,
    int cursorLength
)
{
    int position = 0;
    bool hasChanged;
    cursor[0] = '\0';
    if (!Json_Consume(json, position, '{'))
    {
        return false;
    }

    char property[24];
    do
    {
        if (!Json_ReadString(json, position, property, sizeof(property))
            || !Json_Consume(json, position, ':'))
        {
            return false;
        }
        if (StrEqual(property, "cursor"))
        {
            if (!Json_ReadString(json, position, cursor, cursorLength))
            {
                return false;
            }
        }
        else if (StrEqual(property, "changed"))
        {
            if (!AutoRefresh_ParseIds(json, position, changed))
            {
                return false;
            }
            hasChanged = true;
        }
        else if (!Json_SkipValue(json, position))
        {
            return false;
        }
    }
    while (Json_Consume(json, position, ','));

    return hasChanged
        && Json_Consume(json, position, '}')
        && AutoRefresh_IsCursor(cursor);
}

static bool AutoRefresh_ParseIds(
    const char[] json,
    int &position,
    ArrayList changed
)
{
    if (!Json_Consume(json, position, '['))
    {
        return false;
    }
    if (Json_Consume(json, position, ']'))
    {
        return true;
    }

    char steamId[32];
    do
    {
        if (!Json_ReadString(json, position, steamId, sizeof(steamId)))
        {
            return false;
        }
        changed.PushString(steamId);
    }
    while (Json_Consume(json, position, ','));
    return Json_Consume(json, position, ']');
}

// The cursor goes back into a URL as it came, so only its own alphabet is
// accepted.
static bool AutoRefresh_IsCursor(const char[] cursor)
{
    for (int index = 0; cursor[index] != '\0'; index++)
    {
        if (!IsCharNumeric(cursor[index])
            && cursor[index] != ':'
            && cursor[index] != ',')
        {
            return false;
        }
    }
    int length = strlen(cursor);
    return length > 0 && length < AUTOREFRESH_MAX_CURSOR;
}
