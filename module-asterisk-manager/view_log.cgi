#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Download or display a full log file

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&acl_can('logs') || &error($text{'eacl'});

my $path = $in{'log'};
my @logs = &list_log_files();
my ($found) = grep { $_->[0] eq $path } @logs;
&error(&text('logs_efile', $path)) if (!$found);
&error(&text('logs_efile', &html_escape($path))) if (!-r $path);

my $out = &read_file_contents($path);
if ($in{'download'}) {
	print "Content-Type: application/octet-stream\n";
	print "Content-Disposition: attachment; filename=".
	      &urlize(($found->[1] =~ /([^\/]+)$/)[0])."\n";
	print "Content-Length: ".length($out)."\n\n";
	print $out;
	}
else {
	&ui_print_header(undef, $text{'logs_title'}, "", undef, 1, 1);
	print "<pre class='am_logview'>";
	print &html_escape($out ne '' ? $out : $text{'logs_none'});
	print "</pre>\n";
	&ui_print_footer("logs.cgi?log=".&urlize($path), $text{'logs_return'});
	}
