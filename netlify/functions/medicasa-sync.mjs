import { getStore } from "@netlify/blobs";

const STORE_NAME = "medicasa-shared-store";
const STATE_KEY = "global_state_v1";

export default async (req, context) => {
  const store = getStore({ name: STORE_NAME, consistency: "strong" });

  if (req.method === "GET") {
    const existing = await store.get(STATE_KEY, { type: "json" });
    return Response.json(existing ?? { empty: true }, {
      headers: {
        "Cache-Control": "no-store, no-cache, must-revalidate",
      },
    });
  }

  if (req.method === "POST") {
    try {
      const incoming = await req.json();
      const current = (await store.get(STATE_KEY, { type: "json" })) ?? {};

      // Merge intelligent: combine users, households, members, invitations, userActiveHouseholdMap, inventory
      const mergedUsers = mergeById(current.users ?? [], incoming.users ?? [], "email");
      const mergedPasswords = { ...(current.passwords ?? {}), ...(incoming.passwords ?? {}) };
      const mergedHouseholds = mergeById(current.households ?? [], incoming.households ?? [], "id");
      const mergedMembers = mergeMembers(current.members ?? [], incoming.members ?? []);
      const mergedInvitations = mergeById(current.invitations ?? [], incoming.invitations ?? [], "code");
      const mergedMap = { ...(current.userActiveHouseholdMap ?? {}), ...(incoming.userActiveHouseholdMap ?? {}) };
      const mergedInventory = incoming.replaceInventory
        ? (incoming.inventory ?? [])
        : mergeById(current.inventory ?? [], incoming.inventory ?? [], "id");

      const finalState = {
        users: mergedUsers,
        passwords: mergedPasswords,
        households: mergedHouseholds,
        members: mergedMembers,
        invitations: mergedInvitations,
        userActiveHouseholdMap: mergedMap,
        inventory: mergedInventory,
        updatedAt: new Date().toISOString(),
      };

      await store.setJSON(STATE_KEY, finalState);
      return Response.json(finalState, {
        headers: {
          "Cache-Control": "no-store, no-cache, must-revalidate",
        },
      });
    } catch (err) {
      return Response.json({ error: String(err) }, { status: 400 });
    }
  }

  return new Response("Method Not Allowed", { status: 405 });
};

function mergeById(existingList, incomingList, keyField) {
  const map = new Map();
  for (const item of existingList) {
    if (item && item[keyField]) {
      map.set(String(item[keyField]).toLowerCase(), item);
    }
  }
  for (const item of incomingList) {
    if (item && item[keyField]) {
      map.set(String(item[keyField]).toLowerCase(), item);
    }
  }
  return Array.from(map.values());
}

function mergeMembers(existingList, incomingList) {
  const map = new Map();
  for (const m of existingList) {
    if (m && m.householdId && m.email) {
      map.set(`${m.householdId}:${String(m.email).toLowerCase()}`, m);
    }
  }
  for (const m of incomingList) {
    if (m && m.householdId && m.email) {
      map.set(`${m.householdId}:${String(m.email).toLowerCase()}`, m);
    }
  }
  return Array.from(map.values());
}
