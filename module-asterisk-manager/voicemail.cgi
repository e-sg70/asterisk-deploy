#!/usr/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Voicemail mailboxes : list, create/edit/delete, folders

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'vm_title'}, "", undef, 1, 1);
&acl_can('voicemail') || &error($text{'eacl'});

my $context = $in{'context'} ne '' ? $in{'context'} : 'default';

if ($in{'saved'}) {
	print &ui_alert(&text('vm_saved', &html_escape($in{'saved'})),
			'success');
	}
if ($in{'deleted'}) {
	print &ui_alert(&text('vm_deleted', &html_escape($in{'deleted'})),
			'success');
	}

print &ui_subheading(&text('vm_context', &html_escape($context)));
my @boxes = &list_voicemail_boxes($context);
print &text('vm_count', scalar(@boxes)),"<p>\n";

print &ui_buttons_start();
print &ui_buttons_row("edit_voicemail.cgi?context=".&urlize($context),
		      $text{'vm_add'}, "");
print &ui_buttons_end();

if (!@boxes) {
	print "<p>",$text{'vm_none'},"<p>\n";
	}
else {
	print &ui_columns_start([ $text{'vm_mailbox'}, $text{'vm_name'},
				  $text{'vm_email'}, $text{'vm_pin'},
				  $text{'vm_attach'}, "", "" ]);
	foreach my $b (sort { $a->{'mailbox'} cmp $b->{'mailbox'} } @boxes) {
		print &ui_columns_row([
			$b->{'mailbox'},
			&html_escape($b->{'name'}),
			&html_escape($b->{'email'}),
			$b->{'pin'} ne '' ? '•' x length($b->{'pin'}) : '-',
			$b->{'options'} =~ /attach=yes/ ? $text{'yes'} :
							   $text{'no'},
			&ui_link("edit_voicemail.cgi?context=".&urlize($context).
				 "&mailbox=".&urlize($b->{'mailbox'}),
				 $text{'edit'}),
			&ui_link("delete_voicemail.cgi?context=".&urlize($context).
				 "&mailbox=".&urlize($b->{'mailbox'}),
				 $text{'del'}) ]);
		}
	print &ui_columns_end();
	}

# Folder stats for single mailbox view request
if ($in{'view'} ne '') {
	my %f = &voicemail_folders($context, $in{'view'});
	print &ui_subheading(&text('vm_folders', &html_escape($in{'view'})));
	if (%f) {
		print &ui_columns_start([ $text{'vm_folder'}, $text{'vm_msgs'} ]);
		foreach my $k (sort keys %f) {
			print &ui_columns_row([ $k, $f{$k} ]);
			}
		print &ui_columns_end();
		}
	else {
		print "<p>",$text{'vm_nofolders'},"<p>\n";
		}
	}

print &ui_hr();
print "<p>".$text{'vm_endpoint_hint'},"<p>\n";
&ui_print_footer("index.cgi", $text{'index_return'});
