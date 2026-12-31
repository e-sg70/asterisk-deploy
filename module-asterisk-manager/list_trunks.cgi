#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# List PJSIP trunks

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'trunk_title'}, "", undef, 1, 1);
&acl_can('trunks') || &error($text{'eacl'});

if ($in{'saved'}) {
	print &ui_alert(&text('trunk_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('trunk_deleted', &html_escape($in{'deleted'})),
			'success');
	}

my @trunks = &list_trunks();
print &text('trunk_cnt', scalar(@trunks)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_trunk.cgi", $text{'trunk_add'}, "");
print &ui_buttons_end();

if (!@trunks) {
	print "<p>",$text{'trunk_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'trunk_id'}, $text{'trunk_host'},
				  $text{'trunk_context'},
				  $text{'trunk_register'},
				  $text{'trunk_ident'}, "" ]);
	foreach my $t (sort { $a->{'id'} cmp $b->{'id'} } @trunks) {
		print &ui_columns_row([
			&ui_link("edit_trunk.cgi?id=".&urlize($t->{'id'}),
				 $t->{'id'}),
			$t->{'static'} ? $t->{'match'} : $t->{'regserver'},
			$t->{'context'},
			$t->{'static'} ? $text{'no'} : $text{'yes'},
			$t->{'match'} ? $text{'yes'} : $text{'no'},
			&ui_link("delete_trunk.cgi?id=".&urlize($t->{'id'}),
				 $text{'trunk_delone'}),
			]);
		}
	print &ui_columns_end();
	}

&ui_print_footer("index.cgi", $text{'index_return'});
