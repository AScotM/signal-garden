#!/usr/bin/env perl
# SPDX-License-Identifier: GPL-3.0-only

use v5.16;
use strict;
use warnings;

package Signal;

use Scalar::Util qw(blessed looks_like_number);
use POSIX qw(isfinite);

use overload
    '+'    => 'combine',
    '-'    => 'subtract',
    '*'    => 'amplify',
    '/'    => 'divide',
    '%'    => 'modulo',
    '**'   => 'power',
    'neg'  => 'negate',
    'abs'  => 'absolute',
    '++'   => 'increment',
    '--'   => 'decrement',
    '<=>'  => 'compare',
    '0+'   => 'strength',
    '""'   => 'to_string',
    'bool' => 'is_alive',
    '='    => 'copy',
    fallback => undef;

sub validate_number {
    my ($value, $description) = @_;

    die "$description must be a finite number\n"
        unless defined($value)
            && !ref($value)
            && looks_like_number($value)
            && isfinite($value);

    return 0 + $value;
}

sub validate_text {
    my ($value, $description) = @_;

    die "$description must be nonempty text without control characters\n"
        unless defined($value)
            && !ref($value)
            && $value =~ /\S/
            && $value !~ /[[:cntrl:]]/;

    return "$value";
}

sub fraction {
    my ($value, $description) = @_;

    my $number = validate_number($value, $description);

    die "$description must be between zero and one\n"
        if $number < 0 || $number > 1;

    return $number;
}

sub new {
    my ($class, $name, $strength, %options) = @_;

    my $threshold = $options{threshold} // 0;
    my $label = $options{label};

    if (defined $label) {
        $label = validate_text($label, 'Signal label');
    }

    return bless {
        name       => validate_text($name, 'Signal name'),
        strength   => validate_number($strength, 'Strength'),
        threshold  => validate_number($threshold, 'Threshold'),
        label      => $label,
        components => ["$name"],
        composite  => 0,
    }, $class;
}

sub name {
    my ($self) = @_;
    return $self->{name};
}

sub strength {
    my ($self) = @_;
    return $self->{strength};
}

sub label {
    my ($self) = @_;
    return $self->{label};
}

sub components {
    my ($self) = @_;
    return [@{$self->{components}}];
}

sub display_name {
    my ($self) = @_;

    return defined($self->{label})
        ? $self->{label}
        : $self->{name};
}

sub threshold {
    my ($self) = @_;
    return $self->{threshold};
}

sub is_alive {
    my ($self) = @_;
    return $self->strength > $self->threshold ? 1 : 0;
}

sub copy {
    my ($self) = @_;

    return bless {
        %$self,
        components => $self->components,
    }, ref($self);
}

sub with_label {
    my ($self, $label) = @_;

    my $copy = $self->copy;
    $copy->{label} = validate_text($label, 'Signal label');

    return $copy;
}

sub with_strength {
    my ($self, $strength) = @_;

    my $copy = $self->copy;
    $copy->{strength} = validate_number($strength, 'Strength');

    return $copy;
}

sub expression {
    my ($self) = @_;

    return '(' . $self->name . ')' if $self->{composite};
    return '(' . $self->name . ')' if $self->name =~ m{[+*/%()-]};

    return $self->name;
}

sub derived {
    my ($self, $name, $value, $parts) = @_;

    my $result = ref($self)->new(
        $name,
        $value,
        threshold => $self->threshold,
    );

    $result->{components} = [@$parts];
    $result->{composite} = 1;

    return $result;
}

sub operand_value {
    my ($other) = @_;

    if (blessed($other) && $other->isa('Signal')) {
        return $other->strength;
    }

    return validate_number($other, 'Arithmetic operand');
}

sub calculate {
    my ($left, $operator, $right) = @_;

    return $left + $right if $operator eq '+';
    return $left - $right if $operator eq '-';
    return $left * $right if $operator eq '*';

    if ($operator eq '/') {
        die "Division by zero\n" if $right == 0;
        return $left / $right;
    }

    if ($operator eq '%') {
        die "Modulo requires integer operands\n"
            if int($left) != $left || int($right) != $right;

        die "Modulo by zero\n" if $right == 0;
        return $left % $right;
    }

    if ($operator eq '**') {
        die "Negative power of zero\n" if $left == 0 && $right < 0;
        die "Fractional power of a negative number\n"
            if $left < 0 && int($right) != $right;

        return $left ** $right;
    }

    die "Unsupported operation $operator\n";
}

sub binary {
    my ($self, $operator, $other, $swap) = @_;

    my $left = $self->strength;
    my $right = operand_value($other);
    my $left_name = $self->expression;
    my $right_name = $right < 0 ? "($right)" : "$right";
    my $left_parts = $self->components;
    my $right_parts = [];

    if (blessed($other)) {
        $right_name = $other->expression;
        $right_parts = $other->components;
    }

    if ($swap) {
        ($left, $right) = ($right, $left);
        ($left_name, $right_name) = ($right_name, $left_name);
        ($left_parts, $right_parts) = ($right_parts, $left_parts);
    }

    my $value = calculate($left, $operator, $right);
    my $name = $left_name . $operator . $right_name;

    return $self->derived($name, $value, [@$left_parts, @$right_parts]);
}

sub combine {
    my ($self, $other, $swap) = @_;
    return $self->binary('+', $other, $swap);
}

sub subtract {
    my ($self, $other, $swap) = @_;
    return $self->binary('-', $other, $swap);
}

sub amplify {
    my ($self, $other, $swap) = @_;
    return $self->binary('*', $other, $swap);
}

sub divide {
    my ($self, $other, $swap) = @_;
    return $self->binary('/', $other, $swap);
}

sub modulo {
    my ($self, $other, $swap) = @_;
    return $self->binary('%', $other, $swap);
}

sub power {
    my ($self, $other, $swap) = @_;
    return $self->binary('**', $other, $swap);
}

sub negate {
    my ($self) = @_;
    return $self->derived('-' . $self->expression, -$self->strength, $self->components);
}

sub absolute {
    my ($self) = @_;
    my $name = 'abs(' . $self->name . ')';

    return $self->derived($name, abs($self->strength), $self->components);
}

sub increment {
    my ($self) = @_;
    $self->{strength} = validate_number($self->strength + 1, 'Increment');
    return $self;
}

sub decrement {
    my ($self) = @_;
    $self->{strength} = validate_number($self->strength - 1, 'Decrement');
    return $self;
}

sub compare {
    my ($self, $other, $swap) = @_;
    my $value = operand_value($other);

    return $swap
        ? $value <=> $self->strength
        : $self->strength <=> $value;
}

sub attenuate {
    my ($self, $factor) = @_;
    return $self * fraction($factor, 'Retained fraction');
}

sub to_string {
    my ($self) = @_;
    my $value = $self->strength;
    my $number = sprintf('%.2f', $value);

    if (abs($value) >= 1e7 || ($value && abs($value) < 0.01)) {
        $number = sprintf('%.3e', $value);
    }

    return $self->display_name . '[' . $number . ']';
}

sub record {
    my ($self) = @_;

    return {
        name       => $self->name,
        label      => $self->label,
        strength   => $self->strength,
        threshold  => $self->threshold,
        state      => $self->is_alive ? 'alive' : 'silent',
        components => $self->components,
    };
}

package Garden;

use Scalar::Util qw(blessed);
use POSIX qw(isfinite);

sub new {
    my ($class, %options) = @_;

    my $name = $options{name} // 'Signal Garden';
    my $limit = $options{history_limit} // 100;
    my $seed = $options{seed} // 42;

    die "History limit must be a nonnegative integer\n"
        unless $limit =~ /\A[0-9]+\z/ && $limit <= 100000;

    die "Seed must be an integer from 1 through 2147483646\n"
        unless $seed =~ /\A[0-9]+\z/ && $seed > 0 && $seed < 2147483647;

    return bless {
        name          => Signal::validate_text($name, 'Garden name'),
        signals       => [],
        tick          => 0,
        seed          => $seed,
        history       => [],
        history_limit => $limit,
    }, $class;
}

sub name {
    my ($self) = @_;
    return $self->{name};
}

sub plant {
    my ($self, @signals) = @_;

    for my $signal (@signals) {
        die "Garden accepts only Signal objects\n"
            unless blessed($signal)
            && $signal->isa('Signal');
    }

    push @{$self->{signals}}, @signals;

    return $self;
}

sub count {
    my ($self) = @_;
    return scalar @{$self->{signals}};
}

sub signals {
    my ($self) = @_;
    return [@{$self->{signals}}];
}

sub alive_count {
    my ($self) = @_;

    return scalar grep {
        $_->is_alive
    } @{$self->{signals}};
}

sub silent_count {
    my ($self) = @_;

    return $self->count - $self->alive_count;
}

sub strongest {
    my ($self) = @_;

    return undef unless $self->count;

    my $strongest = $self->{signals}[0];

    for my $signal (@{$self->{signals}}) {
        $strongest = $signal
            if $signal->strength > $strongest->strength;
    }

    return $strongest;
}

sub weakest {
    my ($self) = @_;

    return undef unless $self->count;

    my $weakest = $self->{signals}[0];

    for my $signal (@{$self->{signals}}) {
        $weakest = $signal
            if $signal->strength < $weakest->strength;
    }

    return $weakest;
}

sub total {
    my ($self) = @_;
    return undef unless $self->count;

    my $value = $self->total_strength;
    die "Combined strength exceeds the numeric range\n" unless defined $value;

    my @names;
    my @parts;

    for my $signal (@{$self->{signals}}) {
        push @names, $signal->expression;
        push @parts, @{$signal->components};
    }

    my $first = $self->{signals}[0];
    my $result = $first->derived(join('+', @names), $value, \@parts);

    return $result->with_label('combined');
}

sub statistics {
    my ($self) = @_;

    my $count = 0;
    my $alive = 0;
    my ($minimum, $maximum);

    my $scale = 0;
    my $mean = 0;
    my $moment = 0;
    my $sum = 0;
    my $correction = 0;
    my $positive = 0;
    my $magnitude = 0;

    for my $signal (@{$self->{signals}}) {
        my $value = $signal->strength;

        $count++;
        $alive++ if $signal->is_alive;

        $minimum = $value if !defined($minimum) || $value < $minimum;
        $maximum = $value if !defined($maximum) || $value > $maximum;

        my $absolute = abs($value);

        if ($absolute > $scale) {
            my $ratio = $scale / $absolute;

            $mean *= $ratio;
            $moment *= $ratio * $ratio;
            $sum *= $ratio;
            $correction *= $ratio;
            $positive *= $ratio;
            $magnitude *= $ratio;
            $scale = $absolute;
        }

        my $scaled = $scale ? $value / $scale : 0;
        my $delta = $scaled - $mean;

        $mean += $delta / $count;
        $moment += $delta * ($scaled - $mean);

        my $next_sum = $sum + $scaled;

        if (abs($sum) >= abs($scaled)) {
            $correction += ($sum - $next_sum) + $scaled;
        } else {
            $correction += ($scaled - $next_sum) + $sum;
        }

        $sum = $next_sum;
        $positive += $scaled if $scaled > 0;
        $magnitude += abs($scaled);
    }

    my $adjusted = $sum + $correction;
    my $total = $adjusted * $scale;
    my $average = $count ? ($adjusted / $count) * $scale : 0;
    my $variance_ratio = $count ? $moment / $count : 0;

    $variance_ratio = 0 if $variance_ratio < 0;
    $variance_ratio = 1 if $variance_ratio > 1;

    my $deviation = sqrt($variance_ratio) * $scale;
    my $variance = $deviation * $deviation;
    my $alive_ratio = $count ? $alive / $count : 0;
    my $balance = $magnitude ? $positive / $magnitude : 0;

    return {
        count              => $count,
        alive              => $alive,
        silent             => $count - $alive,
        total              => isfinite($total) ? $total : undef,
        average            => $average,
        variance           => isfinite($variance) ? $variance : undef,
        standard_deviation => $deviation,
        minimum            => $minimum,
        maximum            => $maximum,
        health_score       => 60 * $alive_ratio + 40 * $balance,
    };
}

sub total_strength {
    my ($self) = @_;
    return $self->statistics->{total};
}

sub average {
    my ($self) = @_;
    return $self->statistics->{average};
}

sub variance {
    my ($self) = @_;
    return $self->statistics->{variance};
}

sub standard_deviation {
    my ($self) = @_;
    return $self->statistics->{standard_deviation};
}

sub minimum {
    my ($self) = @_;
    return $self->statistics->{minimum};
}

sub maximum {
    my ($self) = @_;
    return $self->statistics->{maximum};
}

sub health_score {
    my ($self) = @_;
    return $self->statistics->{health_score};
}

sub normalized {
    my ($self) = @_;

    my $peak = 0;
    for my $signal (@{$self->{signals}}) {
        my $size = abs($signal->strength);
        $peak = $size if $size > $peak;
    }

    my $result = Garden->new(
        name          => $self->name,
        seed          => $self->{seed},
        history_limit => $self->{history_limit},
    );

    for my $signal (@{$self->{signals}}) {
        my $value = $peak ? $signal->strength / $peak : 0;
        $result->plant($signal->with_strength($value));
    }

    return $result;
}

sub tick {
    my ($self) = @_;
    return $self->{tick};
}

sub history {
    my ($self) = @_;
    my @frames;

    for my $frame (@{$self->{history}}) {
        push @frames, {
            tick      => $frame->{tick},
            strengths => [@{$frame->{strengths}}],
        };
    }

    return \@frames;
}

sub step {
    my ($self, %options) = @_;

    my $decay = Signal::fraction($options{decay} // 0.02, 'Decay');
    my $coupling = Signal::fraction($options{coupling} // 0.15, 'Coupling');
    my $noise = Signal::validate_number($options{noise} // 0.05, 'Noise');

    die "Noise cannot be negative\n" if $noise < 0;
    die "Cannot advance an empty garden\n" unless $self->count;

    my $seed = $self->{seed};
    my @current = @{$self->{signals}};
    my @next;

    for my $index (0 .. $#current) {
        my $signal = $current[$index];
        my $left = $current[$index - 1]->strength;
        my $right = $current[($index + 1) % @current]->strength;
        my $neighbors = $left / 2 + $right / 2;

        my $mixed = (1 - $coupling) * $signal->strength
                  + $coupling * $neighbors;

        $seed = ($seed * 16807) % 2147483647;

        my $perturbation = (2 * ($seed / 2147483647) - 1) * $noise;
        my $value = (1 - $decay) * $mixed + $perturbation;

        push @next, $signal->with_strength($value);
    }

    if ($self->{history_limit}) {
        push @{$self->{history}}, {
            tick      => $self->tick,
            strengths => [map { $_->strength } @current],
        };

        shift @{$self->{history}}
            if @{$self->{history}} > $self->{history_limit};
    }

    $self->{signals} = \@next;
    $self->{seed} = $seed;
    $self->{tick}++;

    return $self;
}

sub snapshot {
    my ($self) = @_;

    return {
        name       => $self->name,
        tick       => $self->tick,
        statistics => $self->statistics,
        signals    => [map { $_->record } @{$self->{signals}}],
        history    => $self->history,
    };
}

sub formatted {
    my ($value, $precision) = @_;

    return 'out of range' unless defined $value;

    if (abs($value) >= 1e7 || ($value && abs($value) < 10 ** -$precision)) {
        return sprintf('%.3e', $value);
    }

    return sprintf('%.*f', $precision, $value);
}

sub pulse {
    my ($self) = @_;

    print "\n", $self->name, "  |  tick ", $self->tick, "\n";
    print "=" x 72, "\n";

    if (!$self->count) {
        print "No signals planted\n";
        return;
    }

    printf "%-32s %13s %13s %10s\n", qw(Signal Strength Threshold State);
    print "-" x 72, "\n";

    for my $signal (@{$self->{signals}}) {
        printf "%-32.32s %13s %13s %10s\n",
            $signal->display_name,
            formatted($signal->strength, 2),
            formatted($signal->threshold, 2),
            $signal->is_alive ? 'alive' : 'silent';
    }

    my $stats = $self->statistics;

    print "=" x 72, "\n";
    printf "Signals %d    Alive %d    Silent %d    Health %.2f%%\n",
        @$stats{qw(count alive silent health_score)};

    my @metrics = (
        ['Total strength', 'total', 2],
        ['Average strength', 'average', 2],
        ['Minimum strength', 'minimum', 2],
        ['Maximum strength', 'maximum', 2],
        ['Variance', 'variance', 4],
        ['Standard deviation', 'standard_deviation', 4],
    );

    for my $metric (@metrics) {
        my ($title, $key, $precision) = @$metric;
        printf "%-20s %s\n", $title, formatted($stats->{$key}, $precision);
    }

    print "Strongest            ", $self->strongest, "\n";
    print "Weakest              ", $self->weakest, "\n";
    print "Combined             combined[", formatted($stats->{total}, 2), "]\n";
}

package main;

use Getopt::Long qw(GetOptionsFromArray);
use JSON::PP;
use Encode qw(decode FB_CROAK);
use Time::HiRes qw(sleep);

our $VERSION = '2.0.0';

sub demonstration {
    my $kernel = Signal->new('kernel', 4.2);
    my $network = Signal->new('network', 3.7);
    my $database = Signal->new('database', 2.8);
    my $container = Signal->new('container', 3.3);
    my $silence = Signal->new('silence', 0);
    my $degraded = Signal->new('degraded', -1.5);

    say "Individual signals";
    say "-" x 50;

    for my $signal (
        $kernel,
        $network,
        $database,
        $container,
        $silence,
        $degraded
    ) {
        say $signal;
    }

    say "\nCombining signals";
    say "-" x 50;

    my $infrastructure = $kernel + $network;
    my $backend = $database + $container;
    my $system = $infrastructure + $backend;

    say "Infrastructure: $infrastructure";
    say "Backend:        $backend";
    say "System:         $system";

    say "\nAmplification";
    say "-" x 50;

    my $amplified = $network * 2.5;
    my $reversed = 2.5 * $network;
    my $boosted = $kernel + 5;
    my $reverse_boost = 5 + $kernel;

    say "Network x2.5:   $amplified";
    say "2.5 x Network: $reversed";
    say "Kernel +5:      $boosted";
    say "5 + Kernel:     $reverse_boost";

    say "\nValue-like increment";
    say "-" x 50;

    my $container_copy = $container;

    say "Original before: $container";
    say "Copy before:     $container_copy";

    $container_copy++;

    say "Original after:  $container";
    say "Copy after:      $container_copy";

    say "\nComparison";
    say "-" x 50;

    say $kernel > $database
        ? "$kernel is stronger than $database"
        : "$database is stronger than $kernel";

    say "\nBoolean overload";
    say "-" x 50;

    for my $signal ($kernel, $silence, $degraded) {
        say $signal
            ? "$signal is alive"
            : "$signal is silent";
    }

    say "\nSynthetic signal";
    say "-" x 50;

    my $synthetic =
        ($kernel + $network + $container) * 1.5;

    $synthetic = $synthetic->with_label('synthetic-infrastructure');

    say $synthetic;

    say "\nComponent tracking";
    say "-" x 50;

    say join(
        ', ',
        @{$synthetic->components}
    );

    my $garden = Garden->new(
        name => 'Cybernetic Signal Garden'
    );

    $garden->plant(
        $kernel,
        $network,
        $database,
        $container,
        $silence,
        $degraded,
        $amplified,
        $synthetic
    );

    $garden->pulse;

    say "\nThe garden continues.";}

sub build_garden {
    my ($settings) = @_;

    my $garden = Garden->new(
        name          => 'Cybernetic Signal Garden',
        seed          => $settings->{seed},
        history_limit => $settings->{history},
    );

    my @entries = @{$settings->{signals}};

    if (!@entries) {
        @entries = qw(kernel=4.2 network=3.7 database=2.8 container=3.3 silence=0 degraded=-1.5);
    }

    for my $entry (@entries) {
        my ($name, $value) = split /=/, $entry, 2;

        die "Expected --signal NAME=VALUE\n" unless defined $value;

        my $signal = Signal->new(
            $name,
            $value,
            threshold => $settings->{threshold},
        );

        $garden->plant($signal);
    }

    return $settings->{normalize} ? $garden->normalized : $garden;
}

sub csv_field {
    my ($value) = @_;

    $value =~ s/"/""/g;
    return '"' . $value . '"';
}

sub export_csv {
    my ($garden) = @_;

    my $signals = $garden->signals;
    my $frames = $garden->history;

    push @$frames, {
        tick      => $garden->tick,
        strengths => [map { $_->strength } @$signals],
    };

    print "tick,index,name,strength,threshold,state\r\n";

    for my $frame (@$frames) {
        for my $index (0 .. $#{$frame->{strengths}}) {
            my $signal = $signals->[$index];
            my $value = $frame->{strengths}[$index];
            my $threshold = $signal->threshold;
            my $state = $value > $threshold ? 'alive' : 'silent';

            print join(',',
                $frame->{tick},
                $index,
                csv_field($signal->name),
                $value,
                $threshold,
                $state,
            ), "\r\n";
        }
    }
}

sub advance {
    my ($garden, $settings) = @_;

    $garden->step(
        coupling => $settings->{coupling},
        decay    => $settings->{decay},
        noise    => $settings->{noise},
    );
}

sub dashboard {
    my ($garden, $settings) = @_;

    local $| = 1;

    while (1) {
        print "\e[2J\e[H" if -t STDOUT && !defined $ENV{NO_COLOR};

        $garden->pulse;

        print "\n[Enter] step    [r] run 10    [s] reset    [q] quit > ";

        my $input = <STDIN>;
        last unless defined $input;

        chomp $input;
        last if $input eq 'q';

        if ($input eq 's') {
            $garden = build_garden($settings);
        } elsif ($input eq 'r') {
            for (1 .. 10) {
                advance($garden, $settings);
                print "\e[2J\e[H" if -t STDOUT && !defined $ENV{NO_COLOR};
                $garden->pulse;
                sleep($settings->{interval});
            }
        } elsif ($input eq '') {
            advance($garden, $settings);
        } else {
            print "Unknown command\n";
        }
    }

    print "\n";
}

sub usage {
    print <<'HELP';
Signal Garden 2.0.0

  perl main.pl
  perl main.pl --signal kernel=4.2 --signal network=-1 --steps 10
  perl main.pl --dashboard --seed 42
  perl main.pl --steps 20 --json
  perl main.pl --steps 20 --csv

With no arguments, run the original arithmetic demonstration.

  --signal NAME=VALUE   Repeat to define the ring in order
  --threshold NUMBER    Alive when strength exceeds this value (0)
  --normalize           Scale the initial peak magnitude to one
  --steps N             Advance N ticks before output (0)
  --decay FRACTION      Fraction lost each tick (0.02)
  --coupling FRACTION   Weight of neighboring signals (0.15)
  --noise NUMBER        Maximum absolute perturbation (0.05)
  --seed N              Deterministic generator seed (42)
  --history N           Retain up to N earlier frames (100)
  --dashboard           Enter the interactive terminal
  --interval SECONDS    Delay between dashboard frames (0.25)
  --json                Write a snapshot to standard output
  --csv                 Write retained frames and the current frame
  --version             Print the version
  --help                Display usage
HELP
}

sub run {
    my (@arguments) = @_;

    if (!@arguments) {
        demonstration();
        return;
    }

    my %settings = (
        signals   => [],
        threshold => 0,
        steps     => 0,
        decay     => 0.02,
        coupling  => 0.15,
        noise     => 0.05,
        seed      => 42,
        history   => 100,
        interval  => 0.25,
    );

    Getopt::Long::Configure('no_auto_abbrev', 'no_ignore_case');

    my $parsed = GetOptionsFromArray(
        \@arguments,
        'signal=s'    => $settings{signals},
        'threshold=s' => \$settings{threshold},
        'normalize'   => \$settings{normalize},
        'steps=s'     => \$settings{steps},
        'decay=s'     => \$settings{decay},
        'coupling=s'  => \$settings{coupling},
        'noise=s'     => \$settings{noise},
        'seed=s'      => \$settings{seed},
        'history=s'   => \$settings{history},
        'dashboard'   => \$settings{dashboard},
        'interval=s'  => \$settings{interval},
        'json'        => \$settings{json},
        'csv'         => \$settings{csv},
        'version'     => \$settings{version},
        'help'        => \$settings{help},
    );

    die "Invalid arguments. Try --help\n" unless $parsed && !@arguments;

    return usage() if $settings{help};

    if ($settings{version}) {
        say $VERSION;
        return;
    }

    my @modes = grep { $settings{$_} } qw(dashboard json csv);
    die "Select only one output mode\n" if @modes > 1;

    die "Steps must be a nonnegative integer up to 1000000\n"
        unless $settings{steps} =~ /\A[0-9]+\z/ && $settings{steps} <= 1000000;

    Signal::fraction($settings{decay}, 'Decay');
    Signal::fraction($settings{coupling}, 'Coupling');

    for my $field (qw(noise interval)) {
        my $number = Signal::validate_number($settings{$field}, $field);
        die "$field cannot be negative\n" if $number < 0;
    }

    my $garden = build_garden(\%settings);

    for (1 .. $settings{steps}) {
        advance($garden, \%settings);
    }

    if ($settings{dashboard}) {
        dashboard($garden, \%settings);
    } elsif ($settings{json}) {
        my $encoder = JSON::PP->new->pretty->canonical->ascii;
        print $encoder->encode($garden->snapshot);
    } elsif ($settings{csv}) {
        export_csv($garden);
    } else {
        $garden->pulse;
    }
}

unless (caller) {
    my $success = eval {
        binmode STDOUT, ':encoding(UTF-8)';
        binmode STDERR, ':encoding(UTF-8)';

        my @arguments;
        for my $argument (@ARGV) {
            my $bytes = $argument;
            push @arguments, decode('UTF-8', $bytes, FB_CROAK);
        }

        run(@arguments);
        1;
    };

    if (!$success) {
        print STDERR "signal-garden: $@";
        exit 1;
    }
}

1;
