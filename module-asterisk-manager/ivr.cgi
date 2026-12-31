#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# IVR builder : list, create/edit/delete voice menus

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'ivr_title'}, "", undef, 1, 1);
&acl_can('ivr') || &error($text{'eacl'});

if ($in{'saved'}) {
	print &ui_alert(&text('ivr_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('ivr_deleted', &html_escape($in{'deleted'})),
			'success');
	}

print &ui_subheading($text{'ivr_list'});
my @ivrs = &list_ivrs();
print &text('ivr_count', scalar(@ivrs)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_ivr.cgi", $text{'ivr_add'}, "");
print &ui_buttons_end();

if (!@ivrs) {
	print "<p>",$text{'ivr_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'ivr_name'}, $text{'ivr_context'},
				  $text{'ctx_extens'}, "", "" ]);
	foreach my $i (sort { $a->{'name'} cmp $b->{'name'} } @ivrs) {
		print &ui_columns_row([
			&ui_link("edit_ivr.cgi?name=".&urlize($i->{'name'}),
				 $i->{'name'}),
			$i->{'context'},
			$i->{'extens'},
			&ui_link("edit_ivr.cgi?name=".&urlize($i->{'name'}),
				 $text{'edit'}),
			&ui_link("delete_ivr.cgi?name=".&urlize($i->{'name'}),
				 $text{'del'}) ]);
		}
	print &ui_columns_end();
	print "<p>".$text{'ivr_include_hint'},"<p>\n";
	}

&ui_print_footer("index.cgi", $text{'index_return'});
