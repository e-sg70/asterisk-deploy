#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Log file viewer

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'logs_title'}, "", undef, 1, 1);
&acl_can('logs') || &error($text{'eacl'});

my @logs = &list_log_files();
my $sel = $in{'log'};
my ($found) = grep { $_->[0] eq $sel } @logs;
if (!$found && @logs) {
	$sel = $logs[0]->[0];
	}
my $lines = $in{'lines'} ne '' ? $in{'lines'} : $config{'log_lines'};

print &ui_form_start("logs.cgi", "get");
print &ui_table_start($text{'logs_file'});
print &ui_table_row($text{'index_logfile'},
	&ui_select("log", $sel, [ map { [ $_->[0], $_->[1] ] } @logs ]));
print &ui_table_row($text{'index_lines'},
	&ui_textbox("lines", $lines, 8));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'index_show'} ] ]);

if ($sel ne '') {
	if (!-r $sel) {
		print &ui_alert(&text('logs_efile', &html_escape($sel)),
				'warning');
		}
	else {
		print &ui_subheading(&html_escape($sel));
		print "<pre class='am_logview'>";
		my $out = &read_log_tail($sel, $lines);
		print &html_escape($out ne '' ? $out : $text{'logs_none'});
		print "</pre>\n";
		print &ui_link("view_log.cgi?log=".&urlize($sel).
			       "&lines=".&urlize($lines).
			       "&download=1", $text{'logs_download'});
		print "<p>\n";
		}
	}

&ui_print_footer("index.cgi", $text{'index_return'});
