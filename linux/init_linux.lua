-- Reforged on Linux, test version: the original game's own data, read in place from the player's Steam copy.
-- No game file is copied or changed. start-reforged.sh writes a copy of this file with the two folders' places on top.
path = {}
local function mount_dir(dir, mountpoint)
    table.insert(path, { dir = dir, mountpoint = mountpoint })
end
mount_dir(GameDir .. '/gamedata/*.scd', '/')
mount_dir(GameDir .. '/movies', '/movies')
mount_dir(GameDir .. '/sounds', '/sounds')
mount_dir(GameDir .. '/maps', '/maps')
mount_dir(GameDir .. '/fonts', '/fonts')
mount_dir(ReforgedDir .. '/data/maps', '/maps')
hook = { '/schook' }
protocols = { 'http', 'https', 'mailto' }
