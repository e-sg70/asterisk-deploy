#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Queues : list, create/edit/delete, live status

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'q_title'}, "", undef, 1, 1);
&acl_can('queues') || &error($text{'eacl'});

if ($in{'saved'}) {
	print &ui_alert(&text('q_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('q_deleted', &html_escape($in{'deleted'})),
			'success');
	}

print &ui_subheading($text{'q_list'});
my @queues = &list_queues();
print &text('q_count', scalar(@queues)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_queue.cgi", $text{'q_add'}, "");
print &ui_buttons_end();

if (!@queues) {
	print "<p>",$text{'q_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'q_name'}, $text{'q_strategy'},
				  $text{'q_timeout'}, $text{'q_wrap'},
				  $text{'q_members'}, "", "" ]);
	foreach my $q (sort { $a->{'name'} cmp $b->{'name'} } @queues) {
		print &ui_columns_row([
			&ui_link("edit_queue.cgi?name=".&urlize($q->{'name'}),
				 $q->{'name'}),
			$q->{'strategy'},
			$q->{'timeout'}."s",
			$q->{'wrapuptime'}."s",
			scalar(@{$q->{'members'}}),
			&ui_link("edit_queue.cgi?name=".&urlize($q->{'name'}),
				 $text{'edit'}),
			&ui_link("delete_queue.cgi?name=".&urlize($q->{'name'}),
				 $text{'del'}) ]);
		}
	print &ui_columns_end();
	}

# Live status
print &ui_subheading($text{'q_live'});
if (@queues) {
	foreach my $q (@queues) {
		print &ui_subheading($q->{'name'});
		print "<pre class='am_logview'>".
		      &html_escape(&queue_live_status($q->{'name'})).
		      "</pre>\n";
		}
	}
else {
	print "<p>",$text{'q_nolive'},"<p>\n";
	}

&ui_print_footer("index.cgi", $text{'index_return'});
