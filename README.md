# Signal Garden 2.0.0

A Perl experiment in operator overloading, signal composition and discrete-time simulation. Signal names such as kernel and network are illustrative. The program uses synthetic values and takes no measurements from the host.

## Run

Use Perl 5.16 or later with its standard modules. Tested with Perl 5.40.1. On a minimal distribution, install the full Perl package and Test::More if they are missing.

```bash
perl main.pl
perl main.pl --help
perl main.pl --dashboard --seed 42
perl main.pl --signal kernel=4.2 --signal network=3.7 --signal silence=0 --steps 10
perl main.pl --steps 50 --seed 7 --json > garden.json
perl main.pl --steps 50 --history 50 --csv > garden.csv
prove -v test.t
```

With no arguments the program runs the original demonstration, including two derived signals. Simulation and export start with six base signals unless you supply one or more --signal options. The order of the options defines the ring. Signal names accept UTF-8 text without control characters. The first equals sign separates name and value.

## Dashboard

Press Enter to advance one tick. Type r and press Enter to run ten steps, s to rebuild the initial garden, or q to quit. Reset returns to tick zero even if you started with --steps. Set --interval to change the delay during a run. NO_COLOR disables terminal clearing.

## Evolution

Every update reads the same previous frame. For each signal the model computes

```text
neighbors = (left + right) / 2
mixed = (1 - coupling) * current + coupling * neighbors
next = (1 - decay) * mixed + noise * (2 * uniform - 1)
```

The endpoints are neighbors. A solitary signal is its own neighbor. With two signals, both adjacent positions refer to the other signal. The model uses a local Park–Miller generator with multiplier 16807 and modulus 2147483647. Reuse the same seed, input order and parameters to replay a run on the same platform.

| Option | Default | Meaning |
| --- | --- | --- |
| --threshold | 0 | A signal is alive strictly above this value |
| --normalize | off | Divide initial strengths by the largest absolute value, keeping zero vectors unchanged |
| --steps | 0 | Initial ticks, up to 1000000 |
| --decay | 0.02 | Fraction lost per tick, from 0 to 1 |
| --coupling | 0.15 | Neighbor weight, from 0 to 1 |
| --noise | 0.05 | Nonnegative perturbation amplitude |
| --seed | 42 | Integer from 1 to 2147483646 |
| --history | 100 | Earlier frames retained, from 0 to 100000 |
| --interval | 0.25 | Seconds between automatic dashboard frames |

The threshold stays fixed during normalization. Use a threshold in normalized units when enabling this option. Use --noise 0 --decay 0 to isolate coupling.

JSON includes the current signals, ordered component names, statistics and earlier strength vectors. CSV emits one row per signal per retained tick, including the current tick. The zero-based index distinguishes duplicate names. Set --history 0 to store only the current frame. History memory grows with signal count times retained frames.

## Perl interface

```perl
use strict;
use warnings;
require './main.pl';

my $a = Signal->new('a', 2);
my $b = Signal->new('b', 3);
my $combined = (($a + $b) * 2)->with_label('pair');

my $garden = Garden->new(seed => 7);
$garden->plant($a, $b, $combined);
$garden->step(noise => 0);
$garden->pulse;
```

Signal implements +, -, *, /, integer %, **, negation, abs, increment, decrement, numeric comparison, numeric conversion, stringification and Boolean activation. Binary results inherit the first signal operand's threshold. Arithmetic records source names in order with duplicates. Simulation retains each channel's identity. Use components for source names and history for earlier strengths. The attenuate method accepts the retained fraction.

## Statistics and limits

Statistics use a scaled online population variance and compensated sum. Health is a heuristic from 0 to 100. It adds 60 times the active fraction to 40 times the positive share of total absolute strength. The latter term is zero when all strengths are zero.

Floating-point precision is finite. An unrepresentable total or variance appears as null in JSON and out of range in the terminal. Creating a combined Signal from an overflowing sum raises an error. Empty gardens have undefined extrema and no combined Signal. Invalid input or a failed arithmetic operation exits the CLI with status 1.

## License

GNU General Public License version 3 only. See LICENSE.
