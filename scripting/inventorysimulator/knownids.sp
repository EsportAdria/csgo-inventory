/*---------------------------------------------------------------------------------------------
 *  Copyright (c) Ian Lucas. All rights reserved.
 *  Licensed under the MIT License. See License.txt in the project root for license information.
 *--------------------------------------------------------------------------------------------*/

// The Inventory holds CS2 items. A CS:GO client has no data for the ones
// added after it, so they are left out before anything is applied.

static bool KnownIds_Has(const int[][] ranges, int count, int id)
{
    for (int index = 0; index < count; index++)
    {
        if (id <= ranges[index][1])
        {
            return id >= ranges[index][0];
        }
    }
    return false;
}

static bool KnownIds_HasSticker(int id)
{
    return KnownIds_Has(g_KnownStickerKits, sizeof(g_KnownStickerKits), id);
}

// Removes what CS:GO does not know from the item. Returns false when the
// whole item has to be left out.
bool KnownIds_Sanitize(InventoryItemKind kind, InventoryItem item)
{
    if (item.stickers != null)
    {
        for (int index = item.stickers.Length - 1; index >= 0; index--)
        {
            StickerItem sticker;
            item.stickers.GetArray(index, sticker, sizeof(sticker));
            if (!KnownIds_HasSticker(sticker.def))
            {
                item.stickers.Erase(index);
            }
        }
    }

    if (item.hasPaint
        && item.paint != 0
        && !KnownIds_Has(g_KnownPaintKits, sizeof(g_KnownPaintKits), item.paint))
    {
        if (kind != InventoryItem_Knife)
        {
            return false;
        }
        // The knife model exists, only its finish does not.
        item.hasPaint = false;
        item.paint = 0;
    }

    if (kind == InventoryItem_MusicKit && item.hasMusicId)
    {
        return KnownIds_Has(
            g_KnownMusicKits,
            sizeof(g_KnownMusicKits),
            item.musicId
        );
    }
    if (kind == InventoryItem_Graffiti && item.hasDef)
    {
        return KnownIds_HasSticker(item.def);
    }
    return true;
}
