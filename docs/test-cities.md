# Test cities and scenarios

From [Pharaoh Heaven's downloads](https://pharaoh.heavengames.com/downloads/), looked through on 23 December 2026: all 1,035 completed cities listed there, by the population their pages give. The first three big cities have been downloaded and tested. The files stay in `work/cities`, private: they belong to their authors.

## Big cities, for loading and speed

| City | People | Size | Why |
|---|---|---|---|
| [141k city](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=1197) | 141,000 | 414 KB | The biggest found |
| [HUGE city](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=1058) | 135,000 | 639 KB | Comes with its empty map and a plan |
| [120KIII](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=1176) | 120,000 | 290 KB | Cleopatra; many people walking and many fires |
| [Master City](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=818) | 100,464 | 311 KB | 360 palatial estates |
| [Alexandria](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=950) | 59,000 | 376 KB | Cleopatra, a campaign city on Very Hard, 200 palatial estates |
| [Hetep](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=717) | 57,000 | 453 KB | A campaign city, stable for years |
| [Atlantis](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=1412) | 40,000 | 457 KB | Canals and heavy ship traffic |

The populations are the authors' own figures.

### Results, 23 December 2026

At 1024x768, silent, with several games running at once. No city needed a fix.

| Check | 141k city | HUGE city | 120KIII |
|---|---|---|---|
| People after loading | 142,135 | 135,266 | 119,993 |
| Steps a second at 90% (the game's table: 45.5) | 43.9 | 43.8 | 43.9 |
| Steps a second at 100% (our limit: 62.5) | not clean: a message paused the city | 59.9 | 59.8 |
| Processor at 90%, of one core | 11% | 10% | 6% |
| Processor over three minutes at 100% | 13% | 14% | 8% |
| Memory | 169 MB | 168 MB | 168 MB |
| Saved under a new name, loaded again after a restart | yes | yes | yes |
| Three minutes at 100%, into the next year | no fault | no fault | no fault |

The 141k city was on screen and running within 0.2 seconds of the click; the others' loading was not timed. While the map scrolls it makes 38 turns a second, and the city stands still: the game does that itself.

## Scenarios

| Scenario | Size | Why |
|---|---|---|
| [Island Village](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=40) | 65 KB | The most downloaded, for Pharaoh |
| [A City On A Silver Platter](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=996) | 96 KB | Made for a big city, up to 20,000 people |
| [Ramses' Secret Treasure Tomb](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=495) | 583 KB | The most downloaded for Cleopatra, and a large file |
| [Cassandra's Crossing](https://pharaoh.heavengames.com/downloads/showfile.php?fileid=533) | 288 KB | A campaign of three maps |

The game's own `Maps` folder has 33 more maps, which need no download.
