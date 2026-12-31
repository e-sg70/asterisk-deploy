#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Play a recording in the browser

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('recordings') || &error($text{'eacl'});

my $file = $in{'file'};
my $dir = &recordings_dir();
&error(&text('rec_eescape')) if ($file !~ /^\Q$dir\E/);
&error(&text('rec_enoexists', &html_escape($file))) if (!-f $file);
my $name = ($file =~ /([^\/]+)$/)[0];

print "Content-Type: text/html; Charset=UTF-8\n\n";
print "<html><head><title>".&html_escape($name)."</title></head><body>\n";
print "<audio controls autoplay src='play_recording_raw.cgi?file=".
      &urlize($file)."'></audio><br>\n";
print &html_escape($name),"<p>\n";
print "<a href='recordings.cgi'>",$text{'rec_return'},"</a>\n";
print "</body></html>\n";
