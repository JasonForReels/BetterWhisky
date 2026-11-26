#!/usr/bin/perl
# Sets one game's Steam launch option in localconfig.vdf. Steam must be closed.
# Usage: launch-option.pl <localconfig.vdf> <appid> <wrapper path>
# Exit: 0 set, 3 the game already has another launch option (left alone), 1 error.
use strict;
use warnings;
my ($file, $appid, $wrapper) = @ARGV;
die "usage\n" unless defined $wrapper;
open my $in, '<', $file or die "$file: $!\n";
my @lines = <$in>;
close $in;
(my $escaped = $wrapper) =~ s/([\\"])/\\$1/g;
my $value = "\\\"$escaped\\\" %command%";
my @want = map { lc } 'UserLocalConfigStore', 'Software', 'Valve', 'Steam', 'apps', $appid;
my (@path, $key, %open_at, $done);
for my $i (0 .. $#lines) {
    my $line = $lines[$i];
    if ($line =~ /^\s*"((?:[^"\\]|\\.)*)"\s*$/) { $key = lc $1; next }
    if ($line =~ /^\s*\{\s*$/) {
        push @path, $key // '';
        $open_at{ join "/", @path } = $i;
        next;
    }
    my $here = join "/", @path;
    if ($line =~ /^\s*\}\s*$/) { pop @path; next }
    next unless $here eq join("/", @want);
    if ($line =~ /^(\s*)"LaunchOptions"(\s+)"((?:[^"\\]|\\.)*)"/i) {
        exit 0 if $3 eq $value;
        exit 3 if $3 ne '' && $3 !~ /steam-wrap\.sh/;
        $lines[$i] = "$1\"LaunchOptions\"$2\"$value\"\n";
        $done = 1;
    }
}
if (!$done) {
    # Add the setting, and the game's own block if Steam has not made one yet.
    my $game = join "/", @want;
    my $apps = join "/", @want[0 .. $#want - 1];
    my ($at, $block) = defined $open_at{$game} ? ($open_at{$game}, 0) : ($open_at{$apps}, 1);
    die "Steam's settings file has no list of games yet\n" unless defined $at;
    my ($indent) = $lines[$at] =~ /^(\s*)/;
    my $t = "$indent\t";
    my @new = $block
        ? ("$t\"$appid\"\n", "$t\{\n", "$t\t\"LaunchOptions\"\t\t\"$value\"\n", "$t}\n")
        : ("$t\"LaunchOptions\"\t\t\"$value\"\n");
    splice @lines, $at + 1, 0, @new;
}
open my $out, '>', "$file.betterwhisky-new" or die "$!\n";
print {$out} @lines;
close $out or die "$!\n";
rename "$file.betterwhisky-new", $file or die "$!\n";
