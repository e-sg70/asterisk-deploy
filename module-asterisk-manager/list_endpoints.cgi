#!/usr/local/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# List internal PJSIP endpoints

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'ep_title'}, "", undef, 1, 1);
&acl_can('endpoints') || &error($text{'eacl'});

if ($in{'saved'}) {
	print &ui_alert(&text('ep_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('ep_deleted', &html_escape($in{'deleted'})),
			'success');
	}

my @eps = &list_endpoints();
print &text('ep_cnt', scalar(@eps)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_endpoint.cgi", $text{'ep_add'}, "");
print &ui_buttons_row("batch_endpoints.cgi", $text{'ep_batch_title'}, "");
print &ui_buttons_end();

if (!@eps) {
	print "<p>",$text{'ep_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'ep_id'}, $text{'ep_callerid'},
				  $text{'ep_context'}, $text{'ep_codecs'},
				  $text{'ep_maxcontacts'},
				  $text{'ep_qualify'}, "" ]);
	foreach my $e (sort { $a->{'id'} cmp $b->{'id'} } @eps) {
		print &ui_columns_row([
			&ui_link("edit_endpoint.cgi?id=".&urlize($e->{'id'}),
				 $e->{'id'}),
			$e->{'callerid'},
			$e->{'context'},
			$e->{'codecs'},
			$e->{'max_contacts'},
			$e->{'qualify'},
			&ui_link("delete_endpoint.cgi?id=".&urlize($e->{'id'}),
				 $text{'ep_delone'}),
			]);
		}
	print &ui_columns_end();
	}

&ui_print_footer("index.cgi", $text{'index_return'});
