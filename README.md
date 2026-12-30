# ttymap-cars

Cars for the 3D view of [ttymap](https://github.com/Kohei-Wada/ttymap):
drive one through the streets, onto the expressways and over the bridges,
with the flight's chase camera and dials.

![The five cars, from behind and from the front quarter](assets/cars.png)

## Install

Declare this repository in your `init.lua`:

```lua
require("ttymap.pack").setup({
    "ttymap/ttymap-cars",
})
```

It needs ttymap 0.20.0 or later. The cars ride on ttymap's flight
plugin, `tps`, which ttymap loads by default. Up to 0.18.1 its *Fly*
list shows the cars too; after it, only *Drive a car* does.

## Use

Open the palette with `:`, run **Drive a car** and choose a car: it starts
where the map is centred, facing as the map faces. Chosen while a car or
an aircraft flies, it takes over from there; the car driven, marked
`driving`, stops. To give *Drive a car* a key, use its id in your `init.lua`:
`ttymap.keymap.set("cars", "D")`.

| Key | What it does |
|---|---|
| `↑` | Throttle |
| `↓` | Brake; from a standstill, reverse |
| `←` `→` | Steer |
| `+` `-` | Camera closer and farther; past the nearest, the driver's seat |
| `f` | Stop |

Holding two keys at once, as throttle and steer, works best in a terminal
with the kitty keyboard protocol, such as kitty, Ghostty or Alacritty. In
others a throttle or brake held first goes on for a second after the
second key is let go; a steer held first stops with it.

The cars keep to the ground, climb ramps onto bridges and expressways,
and stop at walls, and at trees where ttymap knows them. They drive
through road tunnels where ttymap knows them, after 0.17.0; on 0.17.0
they go over the hill, or out on the water.

A car driven out into a bay or a wide river sinks, and a second or two
later stands still on the dry ground it last drove on, facing as it did
there; a key still held does nothing until it is let go. On a bridge or
in a tunnel it never sinks, nor over a narrow canal or along a quay. A car
started on the water drives on it until it has been on dry ground.

## The cars

| Car | Top speed | |
|---|---|---|
| **Red coupe** | 330 km/h | A low wedge-nosed coupe. |
| **Wedge** | 330 km/h | A yellow wedge with a rear wing; it grips and brakes a little harder. |
| **Kei truck** | 110 km/h | Small, narrow and slow, with a flat bed; it turns in 3.6 m, for narrow lanes. |
| **City bus** | 90 km/h | 10.5 m long and 2.5 m wide, slow to gather speed and to stop, and wide-turning; the driver sits high and the camera stands well back. |
| **Formula car** | 350 km/h | Open wheels and wings, very low; the most acceleration, braking and grip. |

## Leave some out

List the ids of the cars you do not want in the flight's `leave_out`:

```lua
require("ttymap.pack").setup({
    "ttymap/ttymap-cars",
    { "Kohei-Wada/ttymap", opts = { tps = { leave_out = { "city_bus", "wedge" } } } },
})
```

The ids are `coupe`, `wedge`, `kei_truck`, `city_bus` and `formula`.
They stay in the *Drive a car* list and say that the car is not in the flight.

## From the five Drive commands

*Drive: red coupe* and the four other commands are now the one *Drive a car*:
run it and choose the car. The old commands had no id, so no key could
be bound to them; *Drive a car* has `cars`. Code that flies a car itself, as
`require("plugin.tps").fly("coupe", at)`, works as before.

## License

Dual-licensed under either of

- Apache License, Version 2.0 ([LICENSE-APACHE](LICENSE-APACHE) or <http://www.apache.org/licenses/LICENSE-2.0>)
- MIT license ([LICENSE-MIT](LICENSE-MIT) or <https://opensource.org/licenses/MIT>)

at your option.
