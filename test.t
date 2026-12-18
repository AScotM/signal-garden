# SPDX-License-Identifier: GPL-3.0-only

use v5.16;
use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;
use JSON::PP;
use Encode qw(encode);

require "$FindBin::Bin/main.pl";

sub close_to {
    my ($actual, $expected, $description) = @_;
    cmp_ok(abs($actual - $expected), '<', 1e-10, $description);
}

sub rejects {
    my ($code, $pattern, $description) = @_;
    eval { $code->() };
    like($@, $pattern, $description);
}

sub garden {
    my (@values) = @_;
    my $result = Garden->new(seed => 13, history_limit => 2);

    for my $value (@values) {
        $result->plant(Signal->new('sample', $value));
    }

    return $result;
}

sub cli {
    my (@args) = @_;
    open my $stream, '-|', $^X, "$FindBin::Bin/main.pl", @args or die $!;
    local $/;
    my $output = <$stream>;
    close $stream or die "CLI failed";
    return $output;
}

my $a = Signal->new('a', 2);
my $b = Signal->new('b', 3);

is(sprintf('%g', $a), '2', 'numeric conversion');
is(($a + $b)->strength, 5, 'addition');
is(($a - $b)->strength, -1, 'subtraction');
is((10 - $a)->strength, 8, 'reverse subtraction');
is((10 / $a)->strength, 5, 'reverse division');
is(($a / 2)->strength, 1, 'division');
is(($b % $a)->strength, 1, 'integer modulo');
is((3 ** $a)->strength, 9, 'reverse power');
is((-$a)->strength, -2, 'negation');
is(abs(-$a)->strength, 2, 'absolute value');
is($a->attenuate(0.5)->strength, 1, 'attenuation');
ok($a < $b && 3 > $a, 'comparisons');
is((($a + $b) * 2)->name, '(a+b)*2', 'grouped addition');
is(($a + $b * 2)->name, 'a+(b*2)', 'grouped multiplication');
is_deeply(($a + $b * $a)->components, [qw(a b a)], 'ordered ancestry');
my $parts = $a->components;
push @$parts, 'other';
is_deeply($a->components, ['a'], 'independent component array');

my $copy = $a;
$copy++;
is($a->strength, 2, 'original remains unchanged');
is($copy->strength, 3, 'increment');
$copy--;
is($copy->strength, 2, 'decrement');
is($a->with_label('new')->display_name, 'new', 'label replacement');
is($a->display_name, 'a', 'original label');
ok(!Signal->new('x', 2, threshold => 2), 'threshold equality is silent');

rejects(sub { my $x = $a / 0 }, qr/zero/, 'zero divisor');
rejects(sub { my $x = $a % 0.5 }, qr/integer/, 'fractional modulo');
rejects(sub { my $x = $a << 1 }, qr/no method/, 'unsupported operator');
rejects(sub { Signal->new('x', 'NaN') }, qr/finite/, 'reject NaN');
rejects(sub { Signal->new('x', 'Inf') }, qr/finite/, 'reject infinity');
rejects(sub { my $x = Signal->new('x', 1e308) * 2 }, qr/finite/, 'overflow');
rejects(sub { $a->attenuate(-1) }, qr/between/, 'negative attenuation');

my $empty = garden();
is($empty->average, 0, 'empty mean');
ok(!defined $empty->total, 'empty total object');
rejects(sub { $empty->plant($a, 42) }, qr/only Signal/, 'reject invalid batch');
is($empty->count, 0, 'atomic planting');

my $sample = garden(1, 2, 3, 4);
close_to($sample->average, 2.5, 'mean');
close_to($sample->variance, 1.25, 'population variance');
close_to($sample->standard_deviation, sqrt(1.25), 'deviation');
is($sample->total->strength, 10, 'combined strength');
is($sample->strongest->strength, 4, 'strongest');
is($sample->weakest->strength, 1, 'weakest');
is($sample->normalized->maximum, 1, 'peak normalization');
is($sample->maximum, 4, 'normalization preserves original');
is(garden(0,0)->normalized->maximum, 0, 'zero normalization');
is(garden(-2,2)->health_score, 50, 'balanced health');
my $huge = garden(1e308, 1e308)->statistics;
ok(!defined $huge->{total}, 'out-of-range sum');
is($huge->{average}, 1e308, 'representable average');
is($huge->{health_score}, 100, 'finite health');
my $opposite = garden(-1e308, 1e308)->statistics;
ok(!defined $opposite->{variance}, 'out-of-range variance');
is($opposite->{standard_deviation}, 1e308, 'representable deviation');

my $ring = garden(0, 4, 8);
$ring->step(decay => 0, coupling => 1, noise => 0);
is_deeply([map { $_->strength } @{$ring->signals}], [6,4,2], 'synchronous step');
$ring->step->step;
is_deeply([map { $_->{tick} } @{$ring->history}], [1,2], 'history limit');
my $history = $ring->history;
$history->[0]{strengths}[0] = 100;
is($ring->history->[0]{strengths}[0], 6, 'history isolation');
rejects(sub { $ring->step(decay => 2) }, qr/between/, 'invalid decay');
is($ring->tick, 3, 'failed step preserves tick');
is_deeply(garden(1,2)->step->snapshot, garden(1,2)->step->snapshot, 'seed replay');

like(cli(), qr/Health 83\.56%/, 'original demo');
my $json = cli('--signal', encode('UTF-8','žemė=2'), '--steps', 3, '--json');
my $data = decode_json($json);
is($data->{signals}[0]{name}, 'žemė', 'UTF-8 name');
is($data->{tick}, 3, 'JSON tick');
is(scalar @{$data->{history}}, 3, 'JSON history');
like(cli('--signal', 'a,"b=2', '--csv'), qr/"a,""b"/, 'CSV quoting');

done_testing();
