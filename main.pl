
use strict;
use warnings;
use feature 'say';

package Signal;

use strict;
use warnings;
use Scalar::Util qw(blessed looks_like_number);

use overload
    '+'    => 'combine',
    '*'    => 'amplify',
    '++'   => 'increment',
    '<=>'  => 'compare',
    '""'   => 'to_string',
    'bool' => 'is_alive',
    '='    => 'copy',
    fallback => 1;

sub validate_number {
    my ($value, $description) = @_;

    die "$description must be a finite numeric value\n"
        if !defined($value)
        || ref($value)
        || !looks_like_number($value)
        || "$value" =~ /(?:nan|inf)/i;

    my $number = 0 + $value;

    die "$description must be finite\n"
        if "$number" =~ /(?:nan|inf)/i;

    return $number;
}

sub new {
    my ($class, $name, $strength, %options) = @_;

    die "Signal name is required\n"
        unless defined($name)
        && !ref($name)
        && length($name);

    my $value = validate_number(
        $strength,
        'Signal strength'
    );

    my $label = exists $options{label}
        ? $options{label}
        : undef;

    if (defined $label) {
        die "Signal label must be a nonempty string\n"
            if ref($label) || !length($label);
    }

    return bless {
        name       => "$name",
        strength   => $value,
        label      => $label,
        components => [$name],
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

sub operand {
    my ($value) = @_;

    if (blessed($value) && $value->isa('Signal')) {
        return (
            $value->{strength},
            $value->{name},
            [@{$value->{components}}],
            1
        );
    }

    my $number = validate_number(
        $value,
        'Arithmetic operand'
    );

    return (
        $number,
        "$number",
        [],
        0
    );
}

sub make_result {
    my ($class, $name, $strength, $components) = @_;

    my $result = $class->new($name, $strength);

    $result->{components} = [@$components];

    return $result;
}

sub combine {
    my ($self, $other, $swap) = @_;

    my ($value, $name, $components, $is_signal) =
        operand($other);

    my $strength = $self->{strength} + $value;

    validate_number($strength, 'Combined strength');

    my $result_name;

    if ($is_signal) {
        $result_name = $swap
            ? "$name+$self->{name}"
            : "$self->{name}+$name";
    } else {
        $result_name = $swap
            ? "$name+$self->{name}"
            : "$self->{name}+$name";
    }

    my @parts = $swap
        ? (@$components, @{$self->{components}})
        : (@{$self->{components}}, @$components);

    return make_result(
        ref($self),
        $result_name,
        $strength,
        \@parts
    );
}

sub amplify {
    my ($self, $other, $swap) = @_;

    my ($value, $name, $components) =
        operand($other);

    my $strength = $self->{strength} * $value;

    validate_number($strength, 'Amplified strength');

    my $result_name = $swap
        ? "$name*$self->{name}"
        : "$self->{name}*$name";

    my @parts = $swap
        ? (@$components, @{$self->{components}})
        : (@{$self->{components}}, @$components);

    return make_result(
        ref($self),
        $result_name,
        $strength,
        \@parts
    );
}

sub copy {
    my ($self) = @_;

    my $copy = ref($self)->new(
        $self->{name},
        $self->{strength},
        (
            defined($self->{label})
                ? (label => $self->{label})
                : ()
        )
    );

    $copy->{components} = [
        @{$self->{components}}
    ];

    return $copy;
}

sub increment {
    my ($self) = @_;

    my $strength = $self->{strength} + 1;

    $self->{strength} = validate_number(
        $strength,
        'Incremented strength'
    );

    return $self;
}

sub compare {
    my ($self, $other, $swap) = @_;

    my ($value) = operand($other);

    return $swap
        ? $value <=> $self->{strength}
        : $self->{strength} <=> $value;
}

sub to_string {
    my ($self) = @_;

    return sprintf(
        "%s[%.2f]",
        $self->display_name,
        $self->{strength}
    );
}

sub is_alive {
    my ($self) = @_;

    return $self->{strength} > 0 ? 1 : 0;
}

package Garden;

use strict;
use warnings;
use Scalar::Util qw(blessed);
use List::Util qw(sum min max);

sub new {
    my ($class, %options) = @_;

    my $name = defined($options{name})
        ? $options{name}
        : 'Signal Garden';

    die "Garden name must be a nonempty string\n"
        if ref($name) || !length($name);

    return bless {
        name    => $name,
        signals => [],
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

sub total_strength {
    my ($self) = @_;

    return 0 unless $self->count;

    return sum(
        map { $_->strength }
        @{$self->{signals}}
    );
}

sub total {
    my ($self) = @_;

    return undef unless $self->count;

    my $total = $self->{signals}[0]->copy;

    for my $index (1 .. $#{$self->{signals}}) {
        $total = $total + $self->{signals}[$index];
    }

    $total->{label} = 'combined';

    return $total;
}

sub average {
    my ($self) = @_;

    return 0 unless $self->count;

    return $self->total_strength / $self->count;
}

sub variance {
    my ($self) = @_;

    return 0 unless $self->count;

    my $mean = $self->average;

    my $sum_squared = sum(
        map {
            ($_->strength - $mean) ** 2
        } @{$self->{signals}}
    );

    return $sum_squared / $self->count;
}

sub standard_deviation {
    my ($self) = @_;

    return sqrt($self->variance);
}

sub minimum {
    my ($self) = @_;

    return undef unless $self->count;

    return min(
        map { $_->strength }
        @{$self->{signals}}
    );
}

sub maximum {
    my ($self) = @_;

    return undef unless $self->count;

    return max(
        map { $_->strength }
        @{$self->{signals}}
    );
}

sub health_score {
    my ($self) = @_;

    return 0 unless $self->count;

    my $alive_ratio =
        $self->alive_count / $self->count;

    my $positive_total = sum(
        map {
            $_->strength > 0
                ? $_->strength
                : 0
        } @{$self->{signals}}
    ) || 0;

    my $negative_total = sum(
        map {
            $_->strength < 0
                ? abs($_->strength)
                : 0
        } @{$self->{signals}}
    ) || 0;

    my $magnitude =
        $positive_total + $negative_total;

    my $balance = $magnitude > 0
        ? $positive_total / $magnitude
        : 0;

    return 100 * (
        0.6 * $alive_ratio +
        0.4 * $balance
    );
}

sub statistics {
    my ($self) = @_;

    return {
        count              => $self->count,
        alive              => $self->alive_count,
        silent             => $self->silent_count,
        total              => $self->total_strength,
        average            => $self->average,
        variance           => $self->variance,
        standard_deviation => $self->standard_deviation,
        minimum            => $self->minimum,
        maximum            => $self->maximum,
        health_score       => $self->health_score,
    };
}

sub pulse {
    my ($self) = @_;

    print "\n", $self->name, "\n";
    print "=" x 64, "\n";

    if (!$self->count) {
        print "No signals planted\n";
        print "=" x 64, "\n";
        return;
    }

    printf "%-44s %10s %8s\n",
        'Signal', 'Strength', 'State';

    print "-" x 64, "\n";

    for my $signal (@{$self->{signals}}) {
        printf "%-44.44s %10.2f %8s\n",
            $signal->display_name,
            $signal->strength,
            $signal->is_alive ? 'alive' : 'silent';
    }

    print "=" x 64, "\n";

    my $stats = $self->statistics;

    printf "Signals:            %d\n",
        $stats->{count};

    printf "Alive:              %d\n",
        $stats->{alive};

    printf "Silent:             %d\n",
        $stats->{silent};

    printf "Total strength:     %.2f\n",
        $stats->{total};

    printf "Average strength:   %.2f\n",
        $stats->{average};

    printf "Minimum strength:   %.2f\n",
        $stats->{minimum};

    printf "Maximum strength:   %.2f\n",
        $stats->{maximum};

    printf "Variance:           %.4f\n",
        $stats->{variance};

    printf "Standard deviation: %.4f\n",
        $stats->{standard_deviation};

    printf "Health score:       %.2f%%\n",
        $stats->{health_score};

    my $strongest = $self->strongest;
    my $weakest = $self->weakest;
    my $total = $self->total;

    print "\n";
    print "Strongest: $strongest\n";
    print "Weakest:   $weakest\n";
    print "Combined:  $total\n";
}

package main;

use strict;
use warnings;
use feature 'say';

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

$synthetic->{label} = 'synthetic-infrastructure';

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

say "\nThe garden continues.";
