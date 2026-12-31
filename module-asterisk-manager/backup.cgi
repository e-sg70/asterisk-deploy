#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Backups : list, create, restore, download, delete

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'bkp_title'}, "", undef, 1, 1);
&acl_can('backup') || &error($text{'eacl'});

if ($in{'created'}) {
	print &ui_alert($text{'bkp_created'}, 'success');
	}
if ($in{'restored'}) {
	print &ui_alert($text{'bkp_restored'}, 'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('bkp_deleted', &html_escape($in{'deleted'})),
			'success');
	}

print &ui_subheading($text{'bkp_about'});
print "<p>".$text{'bkp_about_d'},"<p>\n";

my @bks = &list_backups();
print &text('bkp_count', scalar(@bks)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("create_backup.cgi", $text{'bkp_create'},
		      $text{'bkp_create_d'},
		      [ [ 'comment', '' ] ],
		      &ui_textbox("comment", "", 30));
print &ui_buttons_end();

if (!@bks) {
	print "<p>",$text{'bkp_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'bkp_name'}, $text{'bkp_date'},
				  $text{'bkp_size'}, $text{'bkp_comment'},
				  "", "", "" ]);
	foreach my $b (@bks) {
		my @lt = localtime($b->[3]);
		my $date = sprintf("%04d-%02d-%02d %02d:%02d",
			$lt[5]+1900, $lt[4]+1, $lt[3], $lt[2], $lt[1]);
		print &ui_columns_row([
			$b->[1],
			$date,
			&nice_size($b->[2]),
			&html_escape($b->[4]),
			&ui_link("download_backup.cgi?file=".&urlize($b->[0]),
				 $text{'bkp_download'}),
			&ui_link("restore_backup.cgi?file=".&urlize($b->[0]).
				 "&confirm=1", $text{'bkp_restore'}),
			&ui_link("delete_backup.cgi?file=".&urlize($b->[0]),
				 $text{'del'}) ]);
		}
	print &ui_columns_end();
	}

print "<p>".$text{'bkp_restore_warn'},"<p>\n";
&ui_print_footer("index.cgi", $text{'index_return'});
